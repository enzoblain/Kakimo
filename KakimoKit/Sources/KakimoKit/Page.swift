import Foundation
import Observation

/// The layers of one page, with unlimited undo and redo.
///
/// A page has at least one layer, and exactly one is active: new strokes go to it and erasers
/// work on it. Every edit is recorded on an `UndoManager` as the layers before and after it, so
/// undo and redo are exact whatever the edit was (a stroke, a partial erasure that split
/// several strokes, a merge). Strokes are value types with copy-on-write storage, so a
/// snapshot shares memory with the page until the edit actually changes a stroke.
///
/// The page is observable: undo and redo change the layers outside any view event, and SwiftUI
/// only redraws the canvas if it can see that change.
@MainActor @Observable
public final class Page: Identifiable {
  /// The layers, from bottom to top. Never empty.
  public private(set) var layers: [Layer] {
    didSet {
      // Selected strokes are named by position, which any edit can shift.
      if !selection.isEmpty { selection = [] }
      let outline = layers.map(LayerOutline.init)
      if outline != layerOutline { layerOutline = outline }
      updateHasSelectableContent()
    }
  }

  /// The identity, name and visibility of each layer, bottom first, without their strokes.
  ///
  /// It changes only when one of those does, not with every stroke: the menus and panels that
  /// list the layers read it, so drawing does not rebuild them.
  public private(set) var layerOutline: [LayerOutline]

  /// The selected strokes, on any layer. Not an undo step; cleared by every change to the
  /// layers, so a reference never points at another stroke.
  public internal(set) var selection: Set<StrokeReference> = []

  /// The selected text boxes, pictures and formulas. Not an undo step. They are named by
  /// identity, so edits keep them selected; one that leaves the page leaves the selection.
  public internal(set) var selectedObjects: Set<PageObject> = []

  /// The identity of the active layer. Selection is not undoable; if an undo removes the
  /// active layer, ``activeLayer`` falls back to the top one.
  public private(set) var activeLayerID: Layer.ID

  /// The page size.
  public private(set) var size: PageSize

  /// The paper: its color and printed pattern.
  public private(set) var background: PageBackground

  /// The PDF page shown as the paper, `nil` for a page drawn on ``background`` alone. It never
  /// changes after creation: a PDF page is part of what the page is.
  public let pdf: PDFPageReference?

  /// The highlights over the page's text, in the order they were made.
  public private(set) var highlights: [Highlight]

  /// The text boxes, in the order they were made; later ones draw over earlier ones.
  public private(set) var textBoxes: [TextBox] {
    didSet {
      pruneSelectedObjects()
      updateHasSelectableContent()
    }
  }
  /// The pictures on the page, bottom first. They sit over the paper and the highlights, under
  /// the strokes.
  public private(set) var images: [PageImage] {
    didSet {
      pruneSelectedObjects()
      updateHasSelectableContent()
    }
  }
  /// The LaTeX formulas on the page, bottom first. They draw with the pictures.
  public private(set) var formulas: [PageFormula] {
    didSet {
      pruneSelectedObjects()
      updateHasSelectableContent()
    }
  }

  /// Where edits are recorded. The window's manager makes ⌘Z and ⇧⌘Z work through the Edit
  /// menu; with `nil`, edits apply but cannot be undone.
  @ObservationIgnored public var undoManager: UndoManager?

  /// The text boxes as they were when the open text edit first changed them, `nil` between
  /// edits.
  @ObservationIgnored private var textEditStart: [TextBox]?

  /// The layers as they were when the open erasure gesture started, `nil` between gestures.
  @ObservationIgnored private var erasureStart: [Layer]?

  /// Creates a page with a single layer holding the given strokes.
  ///
  /// - Parameters:
  ///   - size: The page size.
  ///   - background: The paper. Defaults to plain white.
  ///   - strokes: The strokes already on the page, in drawing order.
  ///   - undoManager: Where edits are recorded for undo.
  public convenience init(
    size: PageSize = .a4, background: PageBackground = .plain, strokes: [Stroke] = [],
    undoManager: UndoManager? = nil
  ) {
    self.init(
      size: size, background: background, layers: [Layer(strokes: strokes)],
      undoManager: undoManager)
  }

  /// Creates a page from layers.
  ///
  /// - Parameters:
  ///   - size: The page size.
  ///   - background: The paper.
  ///   - layers: The layers from bottom to top; a page given none gets one empty layer.
  ///   - activeLayerID: The active layer; the top layer if it is `nil` or not among `layers`.
  ///   - pdf: The PDF page shown as the paper, if any.
  ///   - highlights: The highlights over the page's text.
  ///   - textBoxes: The text boxes on the page.
  ///   - images: The pictures on the page.
  ///   - formulas: The LaTeX formulas on the page.
  ///   - undoManager: Where edits are recorded for undo.
  public init(
    size: PageSize = .a4, background: PageBackground = .plain, layers: [Layer],
    activeLayerID: Layer.ID? = nil, pdf: PDFPageReference? = nil,
    highlights: [Highlight] = [], textBoxes: [TextBox] = [],
    images: [PageImage] = [], formulas: [PageFormula] = [], undoManager: UndoManager? = nil
  ) {
    self.pdf = pdf
    self.highlights = highlights
    self.textBoxes = textBoxes
    self.images = images
    self.formulas = formulas
    let layers = layers.isEmpty ? [Layer()] : layers
    self.size = size
    self.background = background
    self.layers = layers
    layerOutline = layers.map(LayerOutline.init)
    self.activeLayerID =
      layers.first { $0.id == activeLayerID }?.id ?? layers[layers.count - 1].id
    self.undoManager = undoManager
    updateHasSelectableContent()
  }

  /// The layer new strokes go to.
  public var activeLayer: Layer { layers[activeIndex] }

  /// The strokes of the active layer, in drawing order.
  public var strokes: [Stroke] { layers[activeIndex].strokes }

  /// The position of the active layer in ``layers``.
  private var activeIndex: Int {
    layers.firstIndex { $0.id == activeLayerID } ?? layers.count - 1
  }

  /// The strokes of the visible layers below the active one, in drawing order.
  public var visibleStrokesBelow: [Stroke] {
    layers[..<activeIndex].filter(\.isVisible).flatMap(\.strokes)
  }

  /// The strokes of the visible layers above the active one, in drawing order.
  public var visibleStrokesAbove: [Stroke] {
    layers[(activeIndex + 1)...].filter(\.isVisible).flatMap(\.strokes)
  }

  /// The strokes to draw, bottom layer first: those of the visible layers only.
  public var visibleStrokes: [Stroke] {
    layers.filter(\.isVisible).flatMap(\.strokes)
  }

  // MARK: Selection

  /// Selects strokes, replacing the current selection or adding to it. References that point
  /// at no stroke, or at a hidden layer, are dropped.
  ///
  /// - Parameters:
  ///   - references: The strokes to select.
  ///   - extending: Whether to keep the current selection and add to it.
  public func select(_ references: Set<StrokeReference>, extending: Bool = false) {
    let valid = references.filter { reference in
      layers.first { $0.id == reference.layerID }.map {
        $0.isVisible && $0.strokes.indices.contains(reference.index)
      } ?? false
    }
    selection = extending ? selection.union(valid) : valid
  }

  /// Selects strokes and objects, replacing the current selection or adding to it.
  /// References to strokes that do not exist or sit on a hidden layer, and to objects that are
  /// not on the page, are dropped.
  ///
  /// - Parameters:
  ///   - references: The strokes to select.
  ///   - objects: The text boxes, pictures and formulas to select.
  ///   - extending: Whether to keep the current selection and add to it.
  public func select(
    _ references: Set<StrokeReference>, objects: Set<PageObject>, extending: Bool = false
  ) {
    select(references, extending: extending)
    let valid = objects.filter(contains)
    selectedObjects = extending ? selectedObjects.union(valid) : valid
  }

  /// Selects every stroke of the visible layers and every text box, picture and formula, as
  /// Edit > Select All does. Not an undo step.
  public func selectAll() {
    var all: Set<StrokeReference> = []
    for layer in layers where layer.isVisible {
      for index in layer.strokes.indices where !layer.strokes[index].isEmpty {
        all.insert(StrokeReference(layerID: layer.id, index: index))
      }
    }
    selection = all
    selectedObjects = Set(
      textBoxes.map { .textBox($0.id) } + images.map { .image($0.id) }
        + formulas.map { .formula($0.id) })
  }

  /// Whether anything is selected: a stroke or an object.
  public var hasSelection: Bool { !selection.isEmpty || !selectedObjects.isEmpty }

  /// Whether the page has anything Select All would select.
  ///
  /// Stored and updated only when it flips, so a view that reads it, such as the enabled state
  /// of Next Annotated Page, is not rebuilt by every stroke.
  public private(set) var hasSelectableContent = false

  /// Sets ``hasSelectableContent`` from the content, only when it changes.
  private func updateHasSelectableContent() {
    let has =
      layers.contains { $0.isVisible && $0.strokes.contains { !$0.isEmpty } }
      || !textBoxes.isEmpty || !images.isEmpty || !formulas.isEmpty
    if has != hasSelectableContent { hasSelectableContent = has }
  }

  /// Whether an object is on the page.
  public func contains(_ object: PageObject) -> Bool {
    switch object {
    case .textBox(let id): textBoxes.contains { $0.id == id }
    case .image(let id): images.contains { $0.id == id }
    case .formula(let id): formulas.contains { $0.id == id }
    }
  }

  /// Empties the selection, strokes and objects alike.
  public func clearSelection() {
    if !selection.isEmpty { selection = [] }
    if !selectedObjects.isEmpty { selectedObjects = [] }
  }

  /// Drops selected objects that are no longer on the page.
  private func pruneSelectedObjects() {
    guard !selectedObjects.isEmpty else { return }
    let kept = selectedObjects.filter(contains)
    if kept != selectedObjects { selectedObjects = kept }
  }

  /// The selected strokes, bottom layer first and in drawing order within a layer.
  public var selectedStrokes: [Stroke] {
    layers.flatMap { layer in
      layer.strokes.indices.filter {
        selection.contains(StrokeReference(layerID: layer.id, index: $0))
      }.map { layer.strokes[$0] }
    }
  }

  // MARK: Page settings

  /// Changes the paper, as one undo step. The strokes are untouched.
  ///
  /// - Parameter new: The new background.
  public func setBackground(_ new: PageBackground) {
    guard new != background else { return }
    let old = background
    background = new
    recordSetting(old: old, new: new, actionName: "Change Paper") { $0.background = $1 }
  }

  /// Resizes the page, as one undo step. The strokes keep their coordinates.
  ///
  /// - Parameter new: The new page size.
  public func setSize(_ new: PageSize) {
    guard new != size else { return }
    let old = size
    size = new
    recordSetting(old: old, new: new, actionName: "Change Page Size") { $0.size = $1 }
  }

  /// Registers the undo that restores a page setting; running it registers the redo.
  private func recordSetting<Value>(
    old: Value, new: Value, actionName: String,
    apply: @escaping (Page, Value) -> Void
  ) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: self) { page in
      MainActor.assumeIsolated {
        apply(page, old)
        page.recordSetting(old: new, new: old, actionName: actionName, apply: apply)
      }
    }
    if !undoManager.isUndoing && !undoManager.isRedoing {
      undoManager.setActionName(localized(actionName))
    }
  }

  // MARK: Highlights

  /// Adds a highlight, as one undo step.
  ///
  /// - Parameter highlight: The highlight to add.
  public func add(_ highlight: Highlight) {
    let old = highlights
    highlights.append(highlight)
    recordSetting(old: old, new: highlights, actionName: "Highlight") { $0.highlights = $1 }
  }

  /// Removes a highlight, as one undo step.
  ///
  /// - Parameter id: The highlight's identity.
  /// - Returns: Whether the page had that highlight.
  @discardableResult
  public func removeHighlight(_ id: Highlight.ID) -> Bool {
    guard highlights.contains(where: { $0.id == id }) else { return false }
    let old = highlights
    highlights.removeAll { $0.id == id }
    recordSetting(old: old, new: highlights, actionName: "Remove Highlight") {
      $0.highlights = $1
    }
    return true
  }

  // MARK: Text boxes

  /// Adds a text box, as one undo step.
  ///
  /// - Parameter box: The box to add.
  public func add(_ box: TextBox) {
    let old = textBoxes
    textBoxes.append(box)
    recordSetting(old: old, new: textBoxes, actionName: "Add Text") { $0.textBoxes = $1 }
  }

  /// Replaces a text box with an edited copy, as one undo step. An edit that changes nothing
  /// records nothing.
  ///
  /// - Parameter box: The box with its new text or style; it is found by its identity.
  /// - Returns: Whether the page had that box.
  @discardableResult
  public func update(_ box: TextBox) -> Bool {
    guard let index = textBoxes.firstIndex(where: { $0.id == box.id }) else { return false }
    guard textBoxes[index] != box else { return true }
    let old = textBoxes
    textBoxes[index] = box
    recordSetting(old: old, new: textBoxes, actionName: "Edit Text") { $0.textBoxes = $1 }
    return true
  }

  /// Shows a text box as it is typed, so a save made mid-edit holds the text.
  ///
  /// The first change of an edit registers one undo step for the whole edit, which marks the
  /// document edited so autosave and closing save the text; later changes only update the
  /// page. Undoing restores the boxes as they were before the edit, redoing as they were when
  /// undone. The edit ends with ``commitText(_:replacing:)``.
  ///
  /// - Parameter box: The box as typed; added if the page does not have it yet. An empty new
  ///   box is not added.
  public func previewTextBox(_ box: TextBox) {
    var new = textBoxes
    if let index = new.firstIndex(where: { $0.id == box.id }) {
      new[index] = box
    } else if !box.text.isEmpty {
      new.append(box)
    }
    guard new != textBoxes else { return }
    if textEditStart == nil {
      textEditStart = textBoxes
      registerTextEditUndo(restoring: textBoxes)
    }
    textBoxes = new
  }

  /// Registers the undo of a text edit; it reads the boxes when it runs, so it covers every
  /// change made after it was registered.
  private func registerTextEditUndo(restoring old: [TextBox]) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: self) { page in
      MainActor.assumeIsolated {
        let current = page.textBoxes
        page.textEditStart = nil
        page.textBoxes = old
        page.recordSetting(old: current, new: old, actionName: "Edit Text") { $0.textBoxes = $1 }
      }
    }
    if !undoManager.isUndoing && !undoManager.isRedoing {
      undoManager.setActionName(localized("Edit Text"))
    }
  }

  /// Ends a text edit. An edit that ``previewTextBox(_:)`` already registered keeps that one
  /// undo step; one that changed nothing before, such as a style change alone, is recorded now.
  ///
  /// - Parameters:
  ///   - box: The box as edited; an empty one removes the box.
  ///   - original: The box as it was before the edit, `nil` for a box that was new.
  public func commitText(_ box: TextBox, replacing original: TextBox?) {
    if textEditStart != nil {
      textEditStart = nil
      if box.text.isEmpty {
        textBoxes.removeAll { $0.id == box.id }
      } else if let index = textBoxes.firstIndex(where: { $0.id == box.id }) {
        textBoxes[index] = box
      } else {
        textBoxes.append(box)
      }
      return
    }
    if box.text.isEmpty {
      removeTextBox(box.id)
    } else if !update(box) {
      add(box)
    }
  }

  /// Removes a text box, as one undo step.
  ///
  /// - Parameter id: The box's identity.
  /// - Returns: Whether the page had that box.
  @discardableResult
  public func removeTextBox(_ id: TextBox.ID) -> Bool {
    guard textBoxes.contains(where: { $0.id == id }) else { return false }
    let old = textBoxes
    textBoxes.removeAll { $0.id == id }
    recordSetting(old: old, new: textBoxes, actionName: "Remove Text") { $0.textBoxes = $1 }
    return true
  }

  // MARK: Images

  /// Adds a picture on top of the others, as one undo step.
  ///
  /// - Parameter image: The picture to add.
  public func add(_ image: PageImage) {
    let old = images
    images.append(image)
    recordSetting(old: old, new: images, actionName: "Insert Image") { $0.images = $1 }
  }

  /// Moves or resizes a picture, as one undo step. A side under ``ImageRenderer/minimumSide``
  /// is raised to it.
  ///
  /// - Parameters:
  ///   - rect: The new rectangle, in page coordinates.
  ///   - id: The picture's identity.
  /// - Returns: Whether the picture changed.
  @discardableResult
  public func setImageRect(_ rect: CGRect, for id: PageImage.ID) -> Bool {
    guard let index = images.firstIndex(where: { $0.id == id }), rect.isFiniteRect else {
      return false
    }
    var rect = rect.standardized
    rect.size.width = max(rect.width, ImageRenderer.minimumSide)
    rect.size.height = max(rect.height, ImageRenderer.minimumSide)
    guard images[index].rect != rect else { return false }
    let old = images
    images[index].rect = rect
    recordSetting(old: old, new: images, actionName: "Resize Image") { $0.images = $1 }
    return true
  }

  /// Removes a picture, as one undo step. Its file stays in the document's attachments, so
  /// undo can bring it back.
  ///
  /// - Parameter id: The picture's identity.
  /// - Returns: Whether the page had that picture.
  @discardableResult
  public func removeImage(_ id: PageImage.ID) -> Bool {
    guard images.contains(where: { $0.id == id }) else { return false }
    let old = images
    images.removeAll { $0.id == id }
    recordSetting(old: old, new: images, actionName: "Delete Image") { $0.images = $1 }
    return true
  }

  /// Sets or clears the link of a picture, as one undo step.
  ///
  /// - Parameters:
  ///   - link: The address to open, `nil` to remove the link. A string that
  ///     ``ObjectLink/normalized(_:)`` rejects is refused.
  ///   - id: The picture's identity.
  /// - Returns: Whether the picture changed.
  @discardableResult
  public func setImageLink(_ link: String?, for id: PageImage.ID) -> Bool {
    guard let index = images.firstIndex(where: { $0.id == id }) else { return false }
    var stored: String?
    if let link {
      guard let normalized = ObjectLink.normalized(link) else { return false }
      stored = normalized
    }
    guard images[index].link != stored else { return false }
    let old = images
    images[index].link = stored
    recordSetting(old: old, new: images, actionName: "Edit Link") { $0.images = $1 }
    return true
  }

  // MARK: Formulas

  /// Adds a formula on top of the others, as one undo step.
  ///
  /// - Parameter formula: The formula to add.
  public func add(_ formula: PageFormula) {
    let old = formulas
    formulas.append(formula)
    recordSetting(old: old, new: formulas, actionName: "Insert Formula") { $0.formulas = $1 }
  }

  /// Replaces a formula with an edited copy, as one undo step. An edit that changes nothing
  /// records nothing.
  ///
  /// - Parameter formula: The formula with its new source or style; found by its identity.
  /// - Returns: Whether the page had that formula.
  @discardableResult
  public func update(_ formula: PageFormula) -> Bool {
    guard let index = formulas.firstIndex(where: { $0.id == formula.id }),
      formula.rect.isFiniteRect
    else { return false }
    guard formulas[index] != formula else { return true }
    let old = formulas
    formulas[index] = formula
    recordSetting(old: old, new: formulas, actionName: "Edit Formula") { $0.formulas = $1 }
    return true
  }

  /// Removes a formula, as one undo step. Its cached PDF stays in the document's attachments,
  /// so undo can bring it back.
  ///
  /// - Parameter id: The formula's identity.
  /// - Returns: Whether the page had that formula.
  @discardableResult
  public func removeFormula(_ id: PageFormula.ID) -> Bool {
    guard formulas.contains(where: { $0.id == id }) else { return false }
    let old = formulas
    formulas.removeAll { $0.id == id }
    recordSetting(old: old, new: formulas, actionName: "Delete Formula") { $0.formulas = $1 }
    return true
  }

  // MARK: Strokes

  /// Adds a finished stroke on top of the active layer, as one undo step. Drawing on a hidden
  /// layer shows it, so ink never disappears as it is drawn.
  ///
  /// - Parameter stroke: The stroke to add.
  public func add(_ stroke: Stroke) {
    var new = layers
    new[activeIndex].strokes.append(stroke)
    new[activeIndex].isVisible = true
    replace(with: new, actionName: "Draw")
  }

  /// Adds several finished strokes on top of the active layer, as one undo step: the marks of
  /// one piece of selected text.
  ///
  /// - Parameter strokes: The strokes to add.
  public func add(_ strokes: [Stroke]) {
    guard !strokes.isEmpty else { return }
    var new = layers
    new[activeIndex].strokes.append(contentsOf: strokes)
    new[activeIndex].isVisible = true
    replace(with: new, actionName: "Mark Text")
  }

  /// Adds a stroke to the active layer in place of earlier ones, as one undo step: what the
  /// shape recognizer does when it joins strokes into a polygon or an arrow.
  ///
  /// - Parameters:
  ///   - stroke: The stroke to add.
  ///   - old: Strokes of the active layer to remove; those no longer there are ignored.
  public func add(_ stroke: Stroke, replacing old: [Stroke]) {
    var new = layers
    for gone in old {
      if let index = new[activeIndex].strokes.lastIndex(of: gone) {
        new[activeIndex].strokes.remove(at: index)
      }
    }
    new[activeIndex].strokes.append(stroke)
    new[activeIndex].isVisible = true
    replace(with: new, actionName: "Draw")
  }

  /// Applies one move of an eraser to the active layer. All moves between ``beginErasure()``
  /// and ``endErasure()`` become a single undo step, so one sweep of the pen undoes in one ⌘Z,
  /// not one per event.
  ///
  /// - Parameter remaining: The active layer's strokes left after the move. Outside a gesture
  ///   it is its own undo step.
  public func erase(leaving remaining: [Stroke]) {
    var new = layers
    new[activeIndex].strokes = remaining
    if erasureStart == nil {
      replace(with: new, actionName: "Erase")
    } else {
      layers = new
    }
  }

  /// Starts grouping the following ``erase(leaving:)`` calls into one undo step.
  public func beginErasure() {
    if erasureStart == nil { erasureStart = layers }
  }

  /// Ends the erasure gesture and records it, unless it removed nothing.
  public func endErasure() {
    guard let start = erasureStart else { return }
    erasureStart = nil
    guard start != layers else { return }
    record(from: start, to: layers, actionName: "Erase")
  }

  // MARK: Layers

  /// Adds an empty layer next to the active one and makes it active, as one undo step.
  ///
  /// - Parameters:
  ///   - name: The layer's name; "Layer N" by default, N being the layer count.
  ///   - below: Whether the layer goes under the active one instead of above it.
  /// - Returns: The new layer.
  @discardableResult
  public func addLayer(named name: String? = nil, below: Bool = false) -> Layer {
    let layer = Layer(name: name ?? String(format: localized("Layer %lld"), layers.count + 1))
    var new = layers
    new.insert(layer, at: below ? activeIndex : activeIndex + 1)
    replace(with: new, actionName: "Add Layer")
    activeLayerID = layer.id
    return layer
  }

  /// Deletes a layer and its strokes, as one undo step. The active layer falls to the one
  /// below, or above for the bottom layer. A page keeps at least one layer.
  ///
  /// - Parameter id: The layer's identity.
  /// - Returns: Whether the layer was deleted.
  @discardableResult
  public func removeLayer(_ id: Layer.ID) -> Bool {
    guard layers.count > 1, let index = layers.firstIndex(where: { $0.id == id }) else {
      return false
    }
    var new = layers
    new.remove(at: index)
    replace(with: new, actionName: "Delete Layer")
    if activeLayerID == id { activeLayerID = new[max(index - 1, 0)].id }
    return true
  }

  /// Inserts a copy of a layer right above it and makes the copy active, as one undo step.
  ///
  /// - Parameter id: The identity of the layer to copy.
  /// - Returns: The copy, or `nil` if the layer is not on this page.
  @discardableResult
  public func duplicateLayer(_ id: Layer.ID) -> Layer? {
    guard let index = layers.firstIndex(where: { $0.id == id }) else { return nil }
    var copy = layers[index]
    copy = Layer(
      name: String(format: localized("%@ copy"), copy.name), isVisible: copy.isVisible,
      strokes: copy.strokes)
    var new = layers
    new.insert(copy, at: index + 1)
    replace(with: new, actionName: "Duplicate Layer")
    activeLayerID = copy.id
    return copy
  }

  /// Moves a layer one step up or down the stack, as one undo step.
  ///
  /// - Parameters:
  ///   - id: The layer's identity.
  ///   - up: Whether it moves toward the top, covering more layers.
  /// - Returns: Whether the order changed; a layer at the end of the stack stays.
  @discardableResult
  public func moveLayer(_ id: Layer.ID, up: Bool) -> Bool {
    guard let index = layers.firstIndex(where: { $0.id == id }) else { return false }
    let target = up ? index + 1 : index - 1
    return moveLayer(from: index, to: target)
  }

  /// Moves a layer to another position in the stack, as one undo step.
  ///
  /// - Parameters:
  ///   - source: The layer's position, 0 being the bottom.
  ///   - destination: The position it ends at, once moved.
  /// - Returns: Whether the order changed.
  @discardableResult
  public func moveLayer(from source: Int, to destination: Int) -> Bool {
    guard layers.indices.contains(source), layers.indices.contains(destination),
      source != destination
    else { return false }
    var new = layers
    new.insert(new.remove(at: source), at: destination)
    replace(with: new, actionName: "Move Layer")
    return true
  }

  /// Shows or hides every layer at once, as one undo step.
  ///
  /// - Parameter isVisible: Whether the layers are drawn.
  /// - Returns: Whether any layer changed.
  @discardableResult
  public func setAllLayersVisible(_ isVisible: Bool) -> Bool {
    guard layers.contains(where: { $0.isVisible != isVisible }) else { return false }
    var new = layers
    for index in new.indices { new[index].isVisible = isVisible }
    replace(with: new, actionName: isVisible ? "Show All Layers" : "Hide All Layers")
    return true
  }

  /// Makes another layer active by its distance from the active one, stopping at the ends of
  /// the stack. Not an undo step.
  ///
  /// - Parameter offset: How many layers up; negative goes down.
  /// - Returns: Whether the active layer changed.
  @discardableResult
  public func activateLayer(offsetBy offset: Int) -> Bool {
    let target = min(max(activeIndex + offset, 0), layers.count - 1)
    guard target != activeIndex else { return false }
    activeLayerID = layers[target].id
    return true
  }

  /// Makes a layer the active one. Not an undo step.
  ///
  /// - Parameter id: The layer's identity.
  /// - Returns: Whether the layer exists on this page.
  @discardableResult
  public func setActiveLayer(_ id: Layer.ID) -> Bool {
    guard layers.contains(where: { $0.id == id }) else { return false }
    activeLayerID = id
    return true
  }

  /// Shows or hides a layer, as one undo step.
  ///
  /// - Parameters:
  ///   - isVisible: Whether the layer is drawn.
  ///   - id: The layer's identity.
  /// - Returns: Whether the visibility changed.
  @discardableResult
  public func setLayerVisible(_ isVisible: Bool, for id: Layer.ID) -> Bool {
    guard let index = layers.firstIndex(where: { $0.id == id }),
      layers[index].isVisible != isVisible
    else { return false }
    var new = layers
    new[index].isVisible = isVisible
    replace(with: new, actionName: isVisible ? "Show Layer" : "Hide Layer")
    return true
  }

  /// Renames a layer, as one undo step. Surrounding whitespace is trimmed and an empty name
  /// is refused.
  ///
  /// - Parameters:
  ///   - name: The new name.
  ///   - id: The layer's identity.
  /// - Returns: Whether the name changed.
  @discardableResult
  public func renameLayer(_ name: String, for id: Layer.ID) -> Bool {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, let index = layers.firstIndex(where: { $0.id == id }),
      layers[index].name != name
    else { return false }
    var new = layers
    new[index].name = name
    replace(with: new, actionName: "Rename Layer")
    return true
  }

  /// Merges a layer into the one right below it, as one undo step: its strokes go on top of
  /// the lower layer's, which keeps its name and visibility, and the merged layer disappears.
  /// The bottom layer has nothing below to merge into.
  ///
  /// - Parameter id: The identity of the layer to merge down.
  /// - Returns: Whether the layers were merged.
  @discardableResult
  public func mergeLayerDown(_ id: Layer.ID) -> Bool {
    guard let index = layers.firstIndex(where: { $0.id == id }), index > 0 else { return false }
    var new = layers
    let upper = new.remove(at: index)
    new[index - 1].strokes += upper.strokes
    replace(with: new, actionName: "Merge Layer")
    if activeLayerID == id { activeLayerID = new[index - 1].id }
    return true
  }

  // MARK: Undo

  /// Everything a selection edit can change at once: the layers and the objects.
  struct Contents: Equatable {
    var layers: [Layer]
    var textBoxes: [TextBox]
    var images: [PageImage]
    var formulas: [PageFormula]
  }

  /// The layers and objects as they are now.
  var contents: Contents {
    Contents(layers: layers, textBoxes: textBoxes, images: images, formulas: formulas)
  }

  /// Replaces the layers and the objects together and records the change as one undo step.
  /// The stroke selection is cleared, as by any change to the layers.
  func replaceContents(with new: Contents, actionName: String) {
    let old = contents
    let kept = (strokes: selection, objects: selectedObjects)
    apply(new)
    recordContents(from: old, to: new, actionName: actionName, selecting: kept)
  }

  private func apply(_ new: Contents) {
    layers = new.layers
    textBoxes = new.textBoxes
    images = new.images
    formulas = new.formulas
  }

  /// Registers the undo that restores `old` contents; running it registers the redo.
  ///
  /// - Parameters:
  ///   - old: The contents to restore.
  ///   - new: The contents the edit made.
  ///   - actionName: The undo menu title.
  ///   - selecting: What was selected before the edit. Undo selects it again, and
  ///     the redo selects what was selected when the undo ran, so a move or transform undoes
  ///     with its objects still selected.
  private func recordContents(
    from old: Contents, to new: Contents, actionName: String,
    selecting: (strokes: Set<StrokeReference>, objects: Set<PageObject>)
  ) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: self) { page in
      MainActor.assumeIsolated {
        let current = (strokes: page.selection, objects: page.selectedObjects)
        page.apply(old)
        // `select` drops what the restored page no longer has, so a stale name never points
        // at another stroke.
        page.clearSelection()
        page.select(selecting.strokes, objects: selecting.objects)
        page.recordContents(from: new, to: old, actionName: actionName, selecting: current)
      }
    }
    if !undoManager.isUndoing && !undoManager.isRedoing {
      undoManager.setActionName(localized(actionName))
    }
  }

  /// Replaces the layers and records the change.
  func replace(with new: [Layer], actionName: String) {
    let old = layers
    layers = new
    record(from: old, to: new, actionName: actionName)
  }

  /// Registers the undo that restores `old`; running it registers the redo that restores `new`.
  private func record(from old: [Layer], to new: [Layer], actionName: String) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: self) { page in
      MainActor.assumeIsolated {
        page.layers = old
        page.record(from: new, to: old, actionName: actionName)
      }
    }
    // During an undo the manager is filling its redo stack, and the name belongs to that step.
    if !undoManager.isUndoing && !undoManager.isRedoing {
      undoManager.setActionName(localized(actionName))
    }
  }
}
