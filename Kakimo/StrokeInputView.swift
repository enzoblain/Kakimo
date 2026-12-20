import AppKit
import KakimoKit
import SwiftUI

/// What a click or drag with the Select Text tool picks.
enum TextPick {
  /// A drag from one point to another; with `rectangle`, the text inside the rectangle they
  /// span (⌥-drag) instead of the text read from one point to the other.
  case drag(CGPoint, CGPoint, rectangle: Bool)
  /// The word or the line under a point (double or triple click).
  case unit(CGPoint, PDFText.Unit)

  /// Whether a drag takes a rectangle: ⌥ flips what the toolbox's switch says.
  static func takesRectangle(option: Bool, switchOn: Bool) -> Bool { option != switchOn }
}

/// The kind of device a stroke is being drawn with, as far as AppKit can tell.
enum InputDevice: Equatable {
  /// A mouse or a trackpad: AppKit does not tell them apart in mouse events.
  case pointer
  /// The tip of a tablet pen.
  case pen
  /// The eraser end of a tablet pen.
  case eraser
}

/// The tool the pointer or the pen's tip acts with.
enum DrawingTool: Hashable {
  /// Draws strokes.
  case pen
  /// Erases only the part of a stroke under the tip.
  case partialEraser
  /// Erases every stroke the tip touches.
  case strokeEraser
  /// Draws wide translucent strokes that leave the ink underneath visible.
  case highlighter
  /// Draws opaque white strokes that hide the ink underneath.
  case whiteout
  /// Shows a fading trail under the tip without drawing anything on the page.
  case laser
  /// Draws a geometric shape between the press point and the release point.
  case shape(ShapeKind)
  /// Draws a smooth curve through the points clicked one by one; a double click ends it.
  case spline
  /// Draws like the pen, then replaces the stroke with the line, rectangle or ellipse it
  /// resembles when the pen lifts, if any.
  case recognizer
  /// Draws straight lines along the edges of a set square laid on the page.
  case setSquare
  /// Draws circular arcs around a center set with a compass.
  case compass
  /// Selects the topmost stroke under a tap, on any visible layer.
  case selectObject
  /// Selects the strokes a dragged rectangle touches, on every visible layer.
  case selectRectangle
  /// Selects the strokes entirely inside a freehand outline, on every visible layer.
  case selectLasso
  /// Drags down from a height of the page to open blank space there, pushing the ink below
  /// down, across pages if needed.
  case verticalSpace
  /// Selects the text of a PDF page, to copy or highlight.
  case selectText
  /// Draws nothing: a click follows the link under it.
  case hand
  /// Places a text box with a click, or edits the one clicked, in place.
  case text
  /// Places a LaTeX formula with a click, or edits the one clicked, in a sheet.
  case latex
  /// Places a picture chosen from a file where the page is clicked.
  case image

  /// The eraser mode of this tool, or `nil` if it is not an eraser.
  var eraserMode: Eraser.Mode? {
    switch self {
    case .pen, .highlighter, .whiteout, .laser, .shape, .spline, .recognizer, .setSquare, .compass,
      .selectObject, .selectRectangle, .selectLasso, .verticalSpace, .selectText, .hand, .text,
      .latex, .image:
      nil
    case .partialEraser: .partial
    case .strokeEraser: .stroke
    }
  }
}

extension DrawingTool {
  /// Whether the tool leaves strokes on the page.
  var drawsStrokes: Bool {
    switch self {
    case .pen, .highlighter, .whiteout, .shape, .spline, .recognizer, .setSquare, .compass: true
    case .partialEraser, .strokeEraser, .laser, .selectObject, .selectRectangle, .selectLasso,
      .verticalSpace, .selectText, .hand, .text, .latex, .image:
      false
    }
  }

  /// Whether the tool selects strokes instead of drawing or erasing.
  var selects: Bool {
    switch self {
    case .selectObject, .selectRectangle, .selectLasso: true
    default: false
    }
  }

  /// The tool whose style this tool uses: every shape tool and the recognizer draw with the
  /// pen's style, so a color picked for one carries over to the others.
  var styleTool: DrawingTool {
    switch self {
    case .shape, .spline, .recognizer, .setSquare, .compass: .pen
    default: self
    }
  }
}

extension DrawingTool {
  /// Whether the tool draws a shape, whose ink (pen or highlighter) is chosen apart.
  var isShapeLike: Bool { styleTool == .pen && self != .pen }

  /// Whether the tool has a size: the drawing tools' width and the erasers' diameter.
  var hasSize: Bool { drawsStrokes || eraserMode != nil }

  /// The style of an eraser: only its width, the tip's diameter, is used.
  static let eraserStyle = Pen(width: ToolSizes.defaultEraser)

  /// The tools that keep a style, by the name it is saved under.
  private static let savedNames: [(name: String, tool: DrawingTool)] = [
    ("pen", .pen), ("highlighter", .highlighter), ("whiteout", .whiteout),
    ("partialEraser", .partialEraser), ("strokeEraser", .strokeEraser),
  ]

  /// The styles tools start with: the saved ones, the defaults for the others.
  static func savedStyles(_ saved: [String: Pen]) -> [DrawingTool: Pen] {
    var styles: [DrawingTool: Pen] = [
      .pen: .standard, .highlighter: .highlighter, .whiteout: .whiteout,
      .partialEraser: eraserStyle, .strokeEraser: eraserStyle,
    ]
    for (name, tool) in savedNames {
      if let pen = saved[name] { styles[tool] = pen }
    }
    return styles
  }

  /// The styles to save, by name.
  static func stylesToSave(_ styles: [DrawingTool: Pen]) -> [String: Pen] {
    Dictionary(
      uniqueKeysWithValues: savedNames.compactMap { name, tool in styles[tool].map { (name, $0) } })
  }
}

/// One input sample as it reaches the drawing view, for the debug overlay.
struct InputSample: Equatable {
  /// The device that produced the sample.
  var device: InputDevice
  /// The sample, in page coordinates.
  var point: StrokePoint
  /// The number of points in the stroke being drawn.
  var pointCount: Int
}

/// The page's input layer: turns mouse, trackpad and tablet events into strokes.
///
/// Its coordinates are the page's own, in points with the origin at the top left, and they
/// stay so at any zoom: the view's frame grows with the zoom while its bounds stay the page,
/// so AppKit redraws the ink at the screen's resolution and converts event positions itself.
struct StrokeInput: NSViewRepresentable {
  /// The page size, in points: the view's bounds, whatever its zoomed frame.
  var pageSize: CGSize
  /// The paper drawn under the strokes.
  var background: PageBackground = .plain
  /// The PDF page drawn as the paper in place of the pattern.
  var pdfPage: CGPDFPage?
  /// The finished strokes of the page, drawn under the one in progress.
  var strokes: [Stroke] = []
  /// The strokes of the visible layers below the active one, drawn under `strokes`.
  var strokesBelow: [Stroke] = []
  /// The strokes of the visible layers above the active one, drawn over `strokes`.
  var strokesAbove: [Stroke] = []
  /// Every layer of the page, which selection hit-tests across, and the strokes selected.
  var layers: [Layer] = []
  /// The selected strokes, outlined over the ink.
  var selection: Set<StrokeReference> = []
  /// The selected text boxes, pictures and formulas, framed over the page.
  var selectedObjects: Set<PageObject> = []
  /// The selected tool. The eraser end of a tablet pen erases whatever tool is selected.
  var tool: DrawingTool = .pen
  /// The style of the strokes drawn by the selected tool.
  var pen: Pen = .standard
  /// The pen tool's style, for a button assigned to the pen while another tool is selected.
  var penToolStyle: Pen = .standard
  /// The diameter of the selected eraser's tip, in points.
  var eraserDiameter = ToolSizes.defaultEraser
  /// Called with the index of a palette color when its number key is pressed.
  var onPaletteColor: (Int) -> Void = { _ in }
  /// Called with -1 or 1 when Shift-Up or Shift-Down asks for the previous or next page.
  var onStepPage: (Int) -> Void = { _ in }
  /// Whether shape endpoints snap to the grid, which is then drawn.
  var snapsToGrid = false
  /// Whether shape directions snap to multiples of 15° and the set square turns in 15° steps.
  var snapsAngles = false
  /// Whether the set square is laid on the current page, over whatever tool is selected.
  var showsSetSquare = false
  /// Called when the pointer or the pen presses on the page, whatever the tool, or a rotation
  /// gesture turns the set square on it.
  var onPress: () -> Void = {}
  /// Whether this is the document's current page, the only one that shows the set square and
  /// the compass.
  var isCurrentPage = true
  /// The highlights over the page's text, drawn under the strokes.
  var highlights: [Highlight] = []
  /// The text boxes of the page, drawn over the strokes.
  var textBoxes: [TextBox] = []
  /// The font, size, alignment and color given to each new text box.
  var textStyle = TextBox(x: 0, y: 0)
  /// Called with a text box once its editing ends, with the box as it was before (`nil` if
  /// new); the owner adds, updates or (when its text is empty) removes it.
  var onTextCommit: (TextBox, TextBox?) -> Void = { _, _ in }
  /// Called as the text is typed, so the page holds it if the document is saved mid-edit.
  var onTextPreview: (TextBox) -> Void = { _ in }
  /// Called with the box when an edit starts.
  var onTextEditStart: (TextBox) -> Void = { _ in }
  /// The areas of the selected text, drawn over the paper.
  var textSelection: [CGRect] = []
  /// Called as a text selection drag moves or a click picks a word or a line; `nil` ends a
  /// selection that a plain click cleared.
  var onSelectText: (TextPick?) -> Void = { _ in }
  /// The PDF page's links, followed by a click with the hand tool or a ⌘-click.
  var links: [PDFLink] = []
  /// The areas of the search results to highlight, in page coordinates.
  var matches: [CGRect] = []
  /// Called with the target of a link that was clicked.
  var onLink: (PDFLinkTarget) -> Void = { _ in }
  /// Called for every sample of the stroke being drawn.
  var onSample: (InputSample) -> Void
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void
  /// Called with a stroke the shape recognizer built from earlier strokes, which it replaces.
  var onReplaceStrokes: ([Stroke], Stroke) -> Void = { _, _ in }
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }
  /// Called when an eraser gesture starts.
  var onEraseStart: () -> Void = {}
  /// Called when an eraser gesture ends.
  var onEraseEnd: () -> Void = {}
  /// Called with the strokes and objects a selection gesture picked, and whether to add them
  /// to the current selection (Shift held) instead of replacing it.
  var onSelect: (Set<StrokeReference>, Set<PageObject>, Bool) -> Void = { _, _, _ in }
  /// Called when Delete, Backspace or Edit > Delete removes the selection.
  var onDelete: () -> Void = {}
  /// Called when Edit > Cut cuts the selection.
  var onCut: () -> Void = {}
  /// Called when the context menu duplicates the selection.
  var onDuplicate: () -> Void = {}
  /// Called when the context menu changes the drawing order of the selection.
  var onReorder: (ZOrderMove) -> Void = { _ in }
  /// Called when the context menu moves the selection to the layer above (`true`) or below.
  var onMoveToLayer: (Bool) -> Void = { _ in }
  /// Called when Edit > Select All selects everything on the page.
  var onSelectAll: () -> Void = {}
  /// Called with the position of a click with the image tool.
  var onImageTool: (CGPoint, CGRect?) -> Void = { _, _ in }
  /// Called with the height where a space gesture started and the distance dragged down, in
  /// points.
  var onInsertSpace: (Double, Double, Bool) -> Void = { _, _, _ in }
  /// Called with the edit a handle or body drag of the selection produced.
  var onTransform: (SelectionEdit) -> Void = { _ in }
  /// Called when the Edit menu copies the selection.
  var onCopy: () -> Void = {}
  /// Called when the Edit menu pastes the clipboard.
  var onPaste: () -> Void = {}
  /// The pictures on the page.
  var images: [PageImage] = []
  /// Finds the decoded picture of an attachment name.
  var imageSource: (String) -> CGImage? = { _ in nil }
  /// Called with a picture and the rectangle a drag moved or resized it to.
  var onChangeImage: (PageImage.ID, CGRect) -> Void = { _, _ in }
  /// Called with the bytes of a picture dropped on the page and the drop position.
  var onDropImage: (Data, CGPoint) -> Void = { _, _ in }
  /// The LaTeX formulas on the page.
  var formulas: [PageFormula] = []
  /// Finds the cached PDF page of a formula's attachment name.
  var formulaSource: (String) -> CGPDFPage? = { _ in nil }
  /// Called with the formula a click with the LaTeX tool hit, `nil` for empty paper, and the
  /// position of the click.
  var onFormulaTap: (PageFormula.ID?, CGPoint) -> Void = { _, _ in }

  func makeNSView(context: Context) -> StrokeInputView {
    let view = StrokeInputView()
    configure(view)
    return view
  }

  func updateNSView(_ view: StrokeInputView, context: Context) {
    configure(view)
  }

  /// Hands every value and callback to the view; the page size goes first, since it sets the
  /// bounds the rest is drawn in.
  private func configure(_ view: StrokeInputView) {
    view.pageSize = pageSize
    view.background = background
    view.pdfPage = pdfPage
    view.strokes = strokes
    view.strokesBelow = strokesBelow
    view.strokesAbove = strokesAbove
    view.layers = layers
    view.selection = selection
    view.selectedObjects = selectedObjects
    view.tool = tool
    view.pen = pen
    view.penToolStyle = penToolStyle
    view.eraserDiameter = eraserDiameter
    view.onPaletteColor = onPaletteColor
    view.onStepPage = onStepPage
    view.snapsToGrid = snapsToGrid
    view.snapsAngles = snapsAngles
    view.showsSetSquare = showsSetSquare
    view.onReplaceStrokes = onReplaceStrokes
    view.onPress = onPress
    view.isCurrentPage = isCurrentPage
    view.highlights = highlights
    view.textBoxes = textBoxes
    view.textStyle = textStyle
    view.onTextCommit = onTextCommit
    view.onTextPreview = onTextPreview
    view.onTextEditStart = onTextEditStart
    view.textSelection = textSelection
    view.onSelectText = onSelectText
    view.links = links
    view.matches = matches
    view.onLink = onLink
    view.onSample = onSample
    view.onStroke = onStroke
    view.onErase = onErase
    view.onEraseStart = onEraseStart
    view.onEraseEnd = onEraseEnd
    view.onSelect = onSelect
    view.onDelete = onDelete
    view.onCut = onCut
    view.onDuplicate = onDuplicate
    view.onReorder = onReorder
    view.onMoveToLayer = onMoveToLayer
    view.onSelectAll = onSelectAll
    view.onImageTool = onImageTool
    view.onInsertSpace = onInsertSpace
    view.onTransform = onTransform
    view.onCopy = onCopy
    view.onPaste = onPaste
    view.images = images
    view.imageSource = imageSource
    view.onChangeImage = onChangeImage
    view.onDropImage = onDropImage
    view.formulas = formulas
    view.formulaSource = formulaSource
    view.onFormulaTap = onFormulaTap
    // An edit moves the selection's box without changing what is selected: its cursors follow.
    if view.hasSelection { view.window?.invalidateCursorRects(for: view) }
  }
}

/// The AppKit view behind ``StrokeInput``.
///
/// AppKit, not SwiftUI, because only `NSEvent` carries tablet pressure, tilt, proximity and
/// the precise timestamps of each sample.
final class StrokeInputView: NSView, NSUserInterfaceValidations {
  /// The finished strokes of the page. Replacing them redraws the whole view.
  var strokes: [Stroke] = [] {
    didSet {
      if strokes != oldValue { needsDisplay = true }
    }
  }
  /// The strokes of the visible layers below the active one; they cannot be erased.
  var strokesBelow: [Stroke] = [] {
    didSet {
      if strokesBelow != oldValue { needsDisplay = true }
    }
  }
  /// The strokes of the visible layers above the active one; they cannot be erased.
  var strokesAbove: [Stroke] = [] {
    didSet {
      if strokesAbove != oldValue { needsDisplay = true }
    }
  }
  /// Every layer of the page, for hit testing across layers.
  var layers: [Layer] = []
  /// The selected strokes, outlined over the ink.
  var selection: Set<StrokeReference> = [] {
    didSet {
      guard selection != oldValue else { return }
      needsDisplay = true
      window?.invalidateCursorRects(for: self)
    }
  }
  /// The selected text boxes, pictures and formulas, framed over the page.
  var selectedObjects: Set<PageObject> = [] {
    didSet {
      guard selectedObjects != oldValue else { return }
      needsDisplay = true
      window?.invalidateCursorRects(for: self)
    }
  }
  /// Called with the strokes and objects a selection gesture picked and whether to extend the
  /// selection.
  var onSelect: (Set<StrokeReference>, Set<PageObject>, Bool) -> Void = { _, _, _ in }
  /// Called when Delete, Backspace or Edit > Delete removes the selection.
  var onDelete: () -> Void = {}
  /// Called when Edit > Cut cuts the selection.
  var onCut: () -> Void = {}
  /// Called when the context menu duplicates the selection.
  var onDuplicate: () -> Void = {}
  /// Called when the context menu changes the drawing order of the selection.
  var onReorder: (ZOrderMove) -> Void = { _ in }
  /// Called when the context menu moves the selection to the layer above (`true`) or below.
  var onMoveToLayer: (Bool) -> Void = { _ in }
  /// Called when Edit > Select All selects everything on the page.
  var onSelectAll: () -> Void = {}
  /// Called with the position of a click with the image tool.
  var onImageTool: (CGPoint, CGRect?) -> Void = { _, _ in }
  /// The points of the selection gesture in progress, `nil` between gestures.
  private var selectionPath: [CGPoint]?
  /// Called with the edit a handle or body drag of the selection produced.
  var onTransform: (SelectionEdit) -> Void = { _ in }
  /// Called when the Edit menu copies the selection.
  var onCopy: () -> Void = {}
  /// Called when the Edit menu pastes the clipboard.
  var onPaste: () -> Void = {}
  /// What a drag that began on the selection grabs: a handle, or the strokes themselves.
  private enum Grip {
    case handle(SelectionHandle)
    case body
  }
  /// The drag of the selection in progress: what is held, where it began and where it is now.
  private var selectionDrag:
    (grip: Grip, start: CGPoint, current: CGPoint, modifiers: NSEvent.ModifierFlags)?
  /// The zoom, 1 being 100 %: the frame grows with it while the bounds stay the page.
  private var viewZoom: Double { pageSize.width > 0 ? frame.width / pageSize.width : 1 }
  /// Called with where a space gesture started, how far it was dragged (positive downwards)
  /// and whether it moves what is above the press instead of what is below.
  var onInsertSpace: (Double, Double, Bool) -> Void = { _, _, _ in }
  /// The hand drag in progress: where it began on the page, and where it began and is now in
  /// the window, which does not move as the pages scroll under it.
  private var handDrag: (start: CGPoint, startInWindow: CGPoint, lastInWindow: CGPoint)?
  /// The start and current heights of the space gesture and whether it moves what is above
  /// the press (Option held), `nil` outside one.
  private var spaceDrag: (start: Double, current: Double, above: Bool)?
  /// How far a press may move and still count as a tap, in points.
  private let tapSlop = 3.0
  /// How far past the page a selection outline touching its edge reaches, in points.
  private static let beyondPage = 100_000.0
  /// How far from ink or a frame a click still hits it, in page points: 7 points on screen at
  /// any zoom, so thin strokes stay easy to pick when zoomed out.
  private var hitReach: Double { 7 / viewZoom }
  /// The page size, in points. Setting it keeps the bounds on the page, so a zoomed frame
  /// scales the drawing instead of changing the coordinates of input.
  var pageSize: CGSize = .zero {
    didSet { fitBoundsToPage() }
  }
  /// The paper drawn under the strokes.
  var background: PageBackground = .plain {
    didSet {
      if background != oldValue { needsDisplay = true }
    }
  }
  /// Called when the pointer or the pen presses on the page, whatever the tool, or a rotation
  /// gesture turns the set square on it.
  var onPress: () -> Void = {}
  /// Whether this is the document's current page. Only the current page shows the set square
  /// and the compass; a page that stops being current commits the spline being placed on it
  /// and drops its compass, so a press on another page sets a new one there.
  var isCurrentPage = true {
    didSet {
      guard isCurrentPage != oldValue else { return }
      needsDisplay = true
      if isCurrentPage { takeKeyboardFromOtherPage() }
      guard !isCurrentPage else { return }
      compass = nil
      // After the update that brought the change: committing hands the stroke to the page,
      // which must not change while SwiftUI is updating its views.
      if !splineControls.isEmpty {
        DispatchQueue.main.async { [weak self] in
          guard let self, !self.isCurrentPage, !self.splineControls.isEmpty else { return }
          self.finishSpline()
        }
      }
    }
  }
  /// The rectangle being dragged with the Image tool, from where it began to where it is.
  var imageToolDrag: (start: CGPoint, current: CGPoint)?
  /// The text boxes of the page, drawn over the strokes. The one being edited is drawn by its
  /// text view instead.
  var textBoxes: [TextBox] = [] {
    didSet {
      if textBoxes != oldValue { needsDisplay = true }
    }
  }
  /// The style of new text boxes. Changing it restyles the box being edited.
  var textStyle = TextBox(x: 0, y: 0) {
    didSet {
      guard textStyle != oldValue, var box = editing?.box else { return }
      box.fontName = textStyle.fontName
      box.size = textStyle.size
      box.isBold = textStyle.isBold
      box.isItalic = textStyle.isItalic
      box.alignment = textStyle.alignment
      box.color = textStyle.color
      // The link follows the popover only when it was changed there, so styling another box
      // does not give it the link of the one edited before.
      if textStyle.link != oldValue.link { box.link = textStyle.link }
      editing?.box = box
      editing?.view.restyle(box)
      needsDisplay = true
    }
  }
  /// Called with a text box once its editing ends.
  var onTextCommit: (TextBox, TextBox?) -> Void = { _, _ in }
  /// Called as the text is typed.
  var onTextPreview: (TextBox) -> Void = { _ in }
  /// Called with the box when an edit starts.
  var onTextEditStart: (TextBox) -> Void = { _ in }
  /// The text box being edited and the text view that edits it.
  private var editing: (box: TextBox, view: TextEditorView)?
  /// Observes the window closing, to end the edit in progress.
  private var closeObserver: (any NSObjectProtocol)?
  /// The edited box as it was before the edit, `nil` for a new box.
  private var editingOriginal: TextBox?
  /// A view that leaves its window ends the edit, so closing the document keeps the text.
  override func viewWillMove(toWindow newWindow: NSWindow?) {
    if newWindow == nil { endTextEditing() }
    super.viewWillMove(toWindow: newWindow)
  }

  /// The highlights over the page's text.
  var highlights: [Highlight] = [] {
    didSet {
      if highlights != oldValue { needsDisplay = true }
    }
  }
  /// The pictures on the page, drawn over the paper and under the strokes.
  var images: [PageImage] = [] {
    didSet { if images != oldValue { needsDisplay = true } }
  }
  /// Finds the decoded picture of an attachment name.
  var imageSource: (String) -> CGImage? = { _ in nil }
  /// The picture selected on its own, which shows a handle on each corner to resize it with
  /// its proportions kept; `nil` when the selection holds anything else.
  private var selectedImage: PageImage.ID? {
    guard selection.isEmpty, selectedObjects.count == 1,
      case .image(let id) = selectedObjects.first
    else { return nil }
    return id
  }
  /// Called with a picture and the rectangle a drag moved or resized it to.
  var onChangeImage: (PageImage.ID, CGRect) -> Void = { _, _ in }
  /// Called with the bytes of a picture dropped on the page and the drop position.
  var onDropImage: (Data, CGPoint) -> Void = { _, _ in }
  /// The LaTeX formulas on the page, drawn with the pictures.
  var formulas: [PageFormula] = [] {
    didSet { if formulas != oldValue { needsDisplay = true } }
  }
  /// Finds the cached PDF page of a formula's attachment name.
  var formulaSource: (String) -> CGPDFPage? = { _ in nil }
  /// Called with the formula a click with the LaTeX tool hit, `nil` for empty paper, and the
  /// position of the click.
  var onFormulaTap: (PageFormula.ID?, CGPoint) -> Void = { _, _ in }
  /// What a drag that began on a picture holds: a corner to resize it, or its body to move it.
  private enum ImageGrip {
    case corner(ImageCorner)
    case body
  }
  /// The picture drag in progress: the picture, what is held, where it began, where it is now
  /// and the picture's rectangle at the start.
  private var imageDrag:
    (
      id: PageImage.ID, grip: ImageGrip, start: CGPoint, current: CGPoint, original: CGRect,
      free: Bool
    )?
  /// The areas of the selected text.
  var textSelection: [CGRect] = [] {
    didSet {
      if textSelection != oldValue { needsDisplay = true }
    }
  }
  /// Called as a text selection drag moves or a click picks a word or a line; `nil` when a
  /// click cleared the selection.
  var onSelectText: (TextPick?) -> Void = { _ in }
  /// Where the text selection drag in progress began.
  private var selectionStart: CGPoint?
  /// Whether the press that began the selection was a double or triple click, which picks a
  /// word or a line and leaves nothing to drag.
  private var selectionIsClick = false
  /// The PDF page drawn as the paper in place of the pattern.
  var pdfPage: CGPDFPage? {
    didSet {
      if pdfPage !== oldValue { needsDisplay = true }
    }
  }
  /// The PDF page's links, followed by a click with the hand tool or a ⌘-click.
  var links: [PDFLink] = []
  /// The areas of the search results to highlight, in page coordinates.
  var matches: [CGRect] = [] {
    didSet {
      if matches != oldValue { needsDisplay = true }
    }
  }
  /// Called with the target of a link that was clicked.
  var onLink: (PDFLinkTarget) -> Void = { _ in }
  /// Called for every sample of the stroke being drawn.
  var onSample: (InputSample) -> Void = { _ in }
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void = { _ in }
  /// Called with a stroke the shape recognizer built from earlier strokes, which it replaces.
  var onReplaceStrokes: ([Stroke], Stroke) -> Void = { _, _ in }
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }
  /// Called when an eraser gesture starts.
  var onEraseStart: () -> Void = {}
  /// Called when an eraser gesture ends.
  var onEraseEnd: () -> Void = {}
  /// The selected tool.
  var tool: DrawingTool = .pen {
    didSet {
      // Control points of an unfinished spline make no sense for another tool.
      if tool != oldValue, !splineControls.isEmpty {
        splineControls = []
        stroke = nil
        needsDisplay = true
      }
      if tool != oldValue, tool != .text { endTextEditing() }
      if tool != oldValue {
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
      }
    }
  }
  /// The style given to each new stroke.
  var pen: Pen = .standard {
    didSet { if pen != oldValue { window?.invalidateCursorRects(for: self) } }
  }
  /// The pen tool's style, for strokes drawn by a button assigned to the pen while another
  /// tool is selected.
  var penToolStyle: Pen = .standard
  /// The diameter of the selected eraser's tip, in points.
  var eraserDiameter = ToolSizes.defaultEraser {
    didSet { if eraserDiameter != oldValue { window?.invalidateCursorRects(for: self) } }
  }
  /// Called with the index of a palette color when its number key is pressed.
  var onPaletteColor: (Int) -> Void = { _ in }
  /// Called with -1 or 1 when Shift-Up or Shift-Down asks for the previous or next page.
  var onStepPage: (Int) -> Void = { _ in }
  /// Whether shape endpoints snap to the grid.
  var snapsToGrid = false {
    didSet { if snapsToGrid != oldValue { needsDisplay = true } }
  }
  /// Whether shape directions snap to multiples of 15°.
  var snapsAngles = false

  /// Whether the set square is laid on the page: it stays while any tool is used, and pen,
  /// highlighter and whiteout strokes started on its edges are drawn straight along them.
  var showsSetSquare = false {
    didSet {
      guard showsSetSquare != oldValue else { return }
      if showsSetSquare, setSquare == nil {
        let origin: (x: Double, y: Double) = (
          Double(pageSize.width) * 0.25, Double(pageSize.height) * 0.4
        )
        setSquare = SetSquare(origin: origin, angle: 0)
      }
      needsDisplay = true
    }
  }
  /// The point marked on the page with the M key while the set square is shown, to measure
  /// from; hidden with the square.
  private var squareMark: (x: Double, y: Double)?
  /// The set square on the page; it appears when it is first shown.
  private var setSquare: SetSquare?
  /// The set square's angle before snapping, which rotation gestures accumulate into.
  private var squareRawAngle = 0.0
  /// The compass on the page, `nil` until one is set.
  private var compass: Compass?
  /// What the pointer is doing with the set square or the compass.
  private enum Instrument {
    case movingSquare(last: CGPoint)
    case drawingAlong(SetSquare.Edge)
    case settingCompass
    case movingCompass(last: CGPoint)
    /// The angle where the arc began and the latest unwrapped angle.
    case drawingArc(start: Double, current: Double)
    /// Drawing a line along a radius, from where the press was (``shapeAnchor``).
    case drawingRadial
  }
  private var instrument: Instrument?
  /// How close to an edge or to the circle a press must be to draw along it, in points.
  private let grabDistance = 10.0

  /// Where the drag of a shape tool started, `nil` outside a shape gesture.
  private var shapeAnchor: StrokePoint?
  /// The control points of the spline being placed.
  private var splineControls: [SplineKnot] = []
  /// Whether the press that placed the last knot is still down: dragging sets its tangent.
  private var settingTangent = false
  /// The strokes the recognizer produced last on this page, oldest first, which the next
  /// recognized stroke may join into a polygon or an arrow.
  private var recognizedStrokes: [Stroke] = []

  /// The laser pointer's trail, which is never saved.
  private var laser = LaserPointer()
  /// Redraws the fading trail until it is gone.
  private var laserTimer: Timer?

  /// The eraser tip radius, in points.
  private var eraserRadius: Double { eraserDiameter / 2 }
  /// The stroke's points as the device reported them, which smoothing averages from.
  private var rawPoints: [StrokePoint] = []
  /// The button that started the gesture in progress, `nil` between gestures.
  private var activeButton: Int?
  /// Whether the gesture in progress is dropped: a resting palm or an unassigned button.
  private var ignoringGesture = false
  /// Drag events still to drop at the start of the current pen gesture.
  private var leadingEventsLeft = 0
  /// The tool of the gesture in progress: the selected one, or the one its button is assigned to.
  private var gestureTool: DrawingTool = .pen
  /// The eraser mode of the gesture in progress, `nil` while drawing or between gestures.
  private var erasing: Eraser.Mode?
  /// Where the eraser tip was at the previous event of the gesture.
  private var eraserPosition: (x: Double, y: Double) = (0, 0)

  /// The stroke being drawn, `nil` between strokes.
  private var stroke: Stroke?
  /// The timestamp of the stroke's first event, which point times are measured from.
  private var strokeStart: TimeInterval = 0
  /// The pen end near the tablet, set by proximity events; `nil` when no pen is near.
  private var tabletDevice: InputDevice?
  /// Monitors that feed `tabletDevice`; see ``viewDidMoveToWindow()``.
  private var localProximityMonitor: Any?
  private var globalProximityMonitor: Any?
  /// The latest Force Touch pressure of the trackpad during the current stroke.
  private var trackpadPressure: Double?

  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([.fileURL, .png, .tiff])
    // Generic pressure gives a continuous force reading instead of a force click at the
    // second stage, which would interrupt the stroke.
    pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryGeneric)
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("StrokeInputView is created in code only")
  }

  // AppKit rescales the bounds along with the frame; put them back on the page.
  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    fitBoundsToPage()
  }

  private func fitBoundsToPage() {
    guard pageSize != .zero, bounds != NSRect(origin: .zero, size: pageSize) else { return }
    bounds = NSRect(origin: .zero, size: pageSize)
    needsDisplay = true
  }

  override var isFlipped: Bool { true }

  // The Edit menu's Copy and Paste reach the page last pressed through the responder chain.
  override var acceptsFirstResponder: Bool { true }

  @objc func copy(_ sender: Any?) { onCopy() }

  @objc func paste(_ sender: Any?) { onPaste() }

  @objc func cut(_ sender: Any?) { onCut() }

  @objc func delete(_ sender: Any?) { onDelete() }

  override func selectAll(_ sender: Any?) { onSelectAll() }

  @objc func duplicate(_ sender: Any?) { onDuplicate() }

  /// Changes the drawing order or the layer of the selection; the menu item's tag says how.
  @objc func arrange(_ sender: Any?) {
    let moves: [ZOrderMove] = [.toFront, .forward, .backward, .toBack]
    guard let tag = (sender as? NSMenuItem)?.tag else { return }
    if moves.indices.contains(tag) {
      onReorder(moves[tag])
    } else {
      onMoveToLayer(tag == moves.count)
    }
  }

  /// Shows the canvas's context menu for a Control-click, or for a right-click with a mouse
  /// whose right button is assigned to nothing (the default), as Mac apps do; Xournal++ has
  /// none. An element under the pointer that is not selected is selected first.
  ///
  /// - Returns: Whether the menu was shown.
  private func showContextMenu(for event: NSEvent) -> Bool {
    guard activeButton == nil, !isTabletEvent(event) else { return false }
    if event.type == .rightMouseDown {
      let settings = InputSettingsStore.shared.settings
      guard settings.assignment(for: .mouseRight) == ToolAssignment.none else { return false }
    } else if !event.modifierFlags.contains(.control) {
      return false
    }
    onPress()
    window?.makeFirstResponder(self)
    let location = convert(event.locationInWindow, from: nil)
    if let hit = hit(at: location) {
      let picked = Self.split([hit])
      if !selection.isSuperset(of: picked.strokes)
        || !selectedObjects.isSuperset(of: picked.objects)
      {
        selection = picked.strokes
        selectedObjects = picked.objects
        onSelect(picked.strokes, picked.objects, false)
      }
    }
    NSMenu.popUpContextMenu(contextMenu(), with: event, for: self)
    return true
  }

  /// The context menu: the Edit menu's selection commands and the drawing order.
  private func contextMenu() -> NSMenu {
    let menu = NSMenu()
    func item(_ title: String.LocalizationValue, _ action: Selector, tag: Int = 0) -> NSMenuItem {
      let item = NSMenuItem(title: String(localized: title), action: action, keyEquivalent: "")
      item.tag = tag
      return item
    }
    menu.addItem(item("Cut", #selector(cut(_:))))
    menu.addItem(item("Copy", #selector(copy(_:))))
    menu.addItem(item("Paste", #selector(paste(_:))))
    menu.addItem(item("Duplicate", #selector(duplicate(_:))))
    menu.addItem(item("Delete", #selector(delete(_:))))
    menu.addItem(.separator())
    menu.addItem(item("Select All", #selector(selectAll(_:))))
    menu.addItem(.separator())
    let arrange = NSMenuItem(title: String(localized: "Arrange"), action: nil, keyEquivalent: "")
    let order = NSMenu()
    let titles = [
      "Bring to Front", "Bring Forward", "Send Backward", "Send to Back", "Move to Layer Above",
      "Move to Layer Below",
    ]
    for (tag, title) in titles.enumerated() {
      if tag == 4 { order.addItem(.separator()) }
      order.addItem(item(String.LocalizationValue(title), #selector(arrange(_:)), tag: tag))
    }
    arrange.submenu = order
    menu.addItem(arrange)
    return menu
  }

  /// Whether a stroke or an object is selected.
  var hasSelection: Bool {
    !selection.isEmpty || !selectedObjects.isEmpty || !textSelection.isEmpty
  }

  /// Whether the page shows anything Select All would pick.
  private var hasContent: Bool {
    layers.contains { $0.isVisible && $0.strokes.contains { !$0.isEmpty } } || !textBoxes.isEmpty
      || !images.isEmpty || !formulas.isEmpty
  }

  func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
    switch item.action {
    case #selector(copy(_:)), #selector(cut(_:)), #selector(delete(_:)),
      #selector(duplicate(_:)), #selector(arrange(_:)):
      hasSelection
    case #selector(selectAll(_:)): hasContent
    case #selector(paste(_:)):
      StrokePasteboard.hasStrokes() || ImageSource.hasImage(on: .general)
        || NSPasteboard.general.string(forType: .string) != nil
    default: true
    }
  }

  // Strokes start on the first click, even when the window is in the background, as a pen
  // touching an inactive window is meant to write, not to activate it first.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    if !showContextMenu(for: event) { begin(event) }
  }
  override func rightMouseDown(with event: NSEvent) {
    if !showContextMenu(for: event) { begin(event) }
  }
  override func otherMouseDown(with event: NSEvent) { begin(event) }
  override func mouseDragged(with event: NSEvent) { move(event) }
  override func rightMouseDragged(with event: NSEvent) { move(event) }
  override func otherMouseDragged(with event: NSEvent) { move(event) }
  override func mouseUp(with event: NSEvent) { end(event) }
  override func rightMouseUp(with event: NSEvent) { end(event) }
  override func otherMouseUp(with event: NSEvent) { end(event) }

  /// The tool a pressed button acts with under the input settings, `nil` for a button
  /// assigned to nothing.
  private func assignedTool(for button: InputButton?, settings: InputSettings) -> DrawingTool? {
    switch button.map(settings.assignment(for:)) ?? .selected {
    case .selected:
      // The eraser end never draws: with a tool that is not an eraser it still erases.
      button == .eraserTip && tool.eraserMode == nil ? .partialEraser : tool
    case .pen: .pen
    case .partialEraser: .partialEraser
    case .strokeEraser: .strokeEraser
    case .hand: .hand
    case .highlighter: .highlighter
    case .whiteout: .whiteout
    case .laser: .laser
    case .selectRectangle: .selectRectangle
    case .text: .text
    case .none: nil
    }
  }

  /// Starts a gesture with the tool the pressed button is assigned to.
  private func begin(_ event: NSEvent) {
    // A second button pressed mid-gesture must not restart it: the first one owns the gesture
    // until its own release.
    guard activeButton == nil else { return }
    activeButton = event.buttonNumber
    let settings = InputSettingsStore.shared.settings
    let isTablet = isTabletEvent(event)
    leadingEventsLeft = isTablet ? settings.ignoredLeadingEvents : 0
    let button = InputButton.resolve(
      buttonNumber: event.buttonNumber, isTablet: isTablet, isEraserEnd: tabletDevice == .eraser)
    // A resting palm, or a button assigned to nothing, is ignored until its release, whatever
    // the tool: it must not draw, select, follow a link or change the current page.
    guard !settings.rejects(isPointer: !isTablet, penIsNear: tabletDevice != nil),
      let mapped = assignedTool(for: button, settings: settings)
    else {
      ignoringGesture = true
      return
    }
    ignoringGesture = false
    gestureTool = mapped
    // A button that switches to another tool ends the spline being placed, which shares the
    // stroke in progress.
    if mapped != .spline, !splineControls.isEmpty { finishSpline() }
    // Likewise for the text box being edited, which the text tool keeps open between clicks.
    if mapped != .text { endTextEditing() }
    onPress()
    window?.makeFirstResponder(self)
    let location = convert(event.locationInWindow, from: nil)
    if gestureTool == .hand {
      // The hand drags the pages; a click that does not move follows the link under it.
      handDrag = (location, event.locationInWindow, event.locationInWindow)
      NSCursor.closedHand.push()
      return
    }
    if event.modifierFlags.contains(.command), followLink(at: location) { return }
    if gestureTool == .latex {
      onFormulaTap(formulas.last { $0.frame.contains(location) }?.id, location)
      return
    }
    if gestureTool == .image {
      // The file panel runs a modal loop that swallows this press's release, so the gesture
      // ends here and the panel opens once the press is handled.
      imageToolDrag = (location, location)
      return
    }
    if gestureTool == .text {
      // A click outside the box being edited ends that edit; it then edits or places another.
      endTextEditing()
      let hit = textBoxes.last { $0.frame.contains(location) }
      editingOriginal = hit
      beginTextEditing(hit ?? newTextBox(at: location))
      return
    }
    if gestureTool == .selectText {
      selectionStart = location
      onSelectText(nil)
      selectionIsClick = event.clickCount >= 2
      if selectionIsClick {
        onSelectText(.unit(location, event.clickCount >= 3 ? .line : .word))
      }
      return
    }
    // The mode is fixed for the whole gesture, so lifting the pen mid-way cannot switch it.
    erasing = gestureTool.eraserMode
    if let mode = erasing {
      onEraseStart()
      eraserPosition = (location.x, location.y)
      erase(mode: mode, to: eraserPosition)
      return
    }
    if gestureTool == .laser {
      pointLaser(at: location)
      return
    }
    if gestureTool == .verticalSpace {
      var y = Double(location.y)
      if gridActive(event) { y = (y / gridSpacing).rounded() * gridSpacing }
      spaceDrag = (y, y, event.modifierFlags.contains(.option))
      needsDisplay = true
      return
    }
    if gestureTool.selects {
      beginSelecting(at: location, event: event)
      return
    }
    if gestureTool == .compass || squareCatches(location, tool: gestureTool) {
      strokeStart = event.timestamp
      beginInstrument(at: location, event: event)
      return
    }
    if case .shape = gestureTool {
      strokeStart = event.timestamp
      shapeAnchor = shapePoint(event)
      return
    }
    if gestureTool == .spline {
      if splineControls.isEmpty { strokeStart = event.timestamp }
      splineControls.append(SplineKnot(point: shapePoint(event)))
      if event.clickCount >= 2 {
        finishSpline()
      } else {
        settingTangent = true
        showSpline()
      }
      return
    }
    // A button assigned to the pen draws with the pen's style, whatever tool is selected.
    stroke = Stroke(pen: gestureTool == tool ? pen : penToolStyle)
    strokeStart = event.timestamp
    trackpadPressure = nil
    rawPoints = []
    add(event)
  }

  /// The pictures as they are drawn: the one being dragged shows where the drag would leave it.
  private var displayedImages: [PageImage] {
    guard let drag = imageDrag, let rect = draggedRect(drag) else { return images }
    return images.map { image in
      var shown = image
      if image.id == drag.id { shown.rect = rect }
      return shown
    }
  }

  /// The rectangle a picture drag would leave the picture in.
  private func draggedRect(
    _ drag: (
      id: PageImage.ID, grip: ImageGrip, start: CGPoint,
      current: CGPoint, original: CGRect, free: Bool
    )
  ) -> CGRect? {
    switch drag.grip {
    case .body:
      return drag.original.offsetBy(
        dx: drag.current.x - drag.start.x, dy: drag.current.y - drag.start.y)
    case .corner(let corner):
      return PageImage(attachment: "", rect: drag.original).rect(
        dragging: corner, to: drag.current, keepsAspectRatio: !drag.free)
    }
  }

  /// Starts resizing the picture selected on its own if the press lands on one of its corners.
  ///
  /// - Returns: Whether the press was taken.
  private func beginImageResize(at location: CGPoint) -> Bool {
    guard let id = selectedImage, let selected = images.first(where: { $0.id == id }),
      let corner = selected.corner(at: location, tolerance: hitReach)
    else { return false }
    imageDrag = (selected.id, .corner(corner), location, location, selected.rect, false)
    return true
  }

  /// What a press with a selection tool does: a double click edits the text box or formula
  /// under it; a press on a handle or inside the selection drags it; with the object tool, a
  /// press on an unselected element selects it and drags it at once; anything else starts a
  /// tap, a rectangle or a lasso, decided when the pointer lifts.
  private func beginSelecting(at location: CGPoint, event: NSEvent) {
    let extending = event.modifierFlags.contains(.shift)
    if event.clickCount == 2, !extending, editObject(at: location) { return }
    if event.modifierFlags.contains(.command), toggleSelection(at: location) { return }
    if beginImageResize(at: location) { return }
    if let grip = grip(at: location, extending: extending) {
      selectionDrag = (grip, location, location, event.modifierFlags)
      // A press inside the selection that never moves is a tap, which selects as usual.
      if case .body = grip { selectionPath = [location] }
      return
    }
    if gestureTool == .selectObject, !extending, let hit = hit(at: location) {
      let picked = Self.split([hit])
      // Shown at once, before the owner's update arrives, so the drag preview has a box.
      selection = picked.strokes
      selectedObjects = picked.objects
      onSelect(picked.strokes, picked.objects, false)
      selectionDrag = (.body, location, location, event.modifierFlags)
      selectionPath = [location]
      return
    }
    selectionPath = [location]
  }

  /// Adds the element under a point to the selection or takes it out, as ⌘-click does in
  /// Finder and Keynote.
  ///
  /// - Returns: Whether there was an element there.
  private func toggleSelection(at location: CGPoint) -> Bool {
    guard let hit = hit(at: location) else { return false }
    let picked = Self.split([hit])
    selection = selection.symmetricDifference(picked.strokes)
    selectedObjects = selectedObjects.symmetricDifference(picked.objects)
    onSelect(selection, selectedObjects, false)
    return true
  }

  /// Opens the text box or formula under a point for editing, as a double click with a
  /// selection tool does.
  ///
  /// - Returns: Whether there was one.
  private func editObject(at location: CGPoint) -> Bool {
    guard case .object(let object) = hit(at: location) else { return false }
    switch object {
    case .textBox(let id):
      guard let box = textBoxes.first(where: { $0.id == id }) else { return false }
      selection = []
      selectedObjects = []
      onSelect([], [], false)
      editingOriginal = box
      beginTextEditing(box)
      return true
    case .formula(let id):
      onFormulaTap(id, location)
      return true
    case .image:
      return false
    }
  }

  /// The topmost element under a point, within the screen-sized reach.
  private func hit(at location: CGPoint) -> PageHit? {
    HitTesting.hit(
      atX: location.x, y: location.y, tolerance: hitReach, layers: layers,
      textBoxes: textBoxes.map { ($0.id, $0.frame) }, images: images.map { ($0.id, $0.frame) },
      formulas: formulas.map { ($0.id, $0.frame) })
  }

  /// Splits hits into the strokes and the objects they name.
  private static func split(_ hits: [PageHit]) -> (
    strokes: Set<StrokeReference>, objects: Set<PageObject>
  ) {
    var strokes: Set<StrokeReference> = []
    var objects: Set<PageObject> = []
    for hit in hits {
      switch hit {
      case .stroke(let reference): strokes.insert(reference)
      case .object(let object): objects.insert(object)
      }
    }
    return (strokes, objects)
  }

  /// The frame of every object on the page.
  private var objectFrames: [(object: PageObject, frame: CGRect)] {
    textBoxes.map { (.textBox($0.id), $0.frame) } + images.map { (.image($0.id), $0.frame) }
      + formulas.map { (.formula($0.id), $0.frame) }
  }

  /// The box around the selected strokes and objects, `nil` when nothing is selected.
  private var selectionBounds: StrokeBounds? {
    var result = HitTesting.bounds(of: selection, in: layers)
    for entry in objectFrames where selectedObjects.contains(entry.object) {
      let f = entry.frame.standardized
      let box = StrokeBounds(minX: f.minX, minY: f.minY, maxX: f.maxX, maxY: f.maxY)
      result = result.map { $0.union(box) } ?? box
    }
    return result
  }

  /// Follows the link of a text box, a picture or the PDF under a point.
  ///
  /// - Returns: Whether there was a link there.
  private func followLink(at location: CGPoint) -> Bool {
    if let url = objectLink(at: location) {
      onLink(.url(url))
      return true
    }
    if let link = links.last(where: { $0.rect.contains(location) }) {
      onLink(link.target)
      return true
    }
    return false
  }

  /// Scrolls the pages by a drag of the hand, in window points.
  private func pan(byX dx: CGFloat, y dy: CGFloat) {
    guard let scrollView = enclosingScrollView else { return }
    let clip = scrollView.contentView
    var origin = clip.bounds.origin
    origin.x -= dx
    origin.y += clip.isFlipped ? dy : -dy
    let target = clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size))
    clip.scroll(to: target.origin)
    scrollView.reflectScrolledClipView(clip)
  }

  override func resetCursorRects() {
    if let cursor = toolCursor ?? Self.systemCursor(for: tool) {
      addCursorRect(visibleRect, cursor: cursor)
    }
    guard tool.selects, let box = selectionBounds else { return }
    // Inside the box the selection moves; each handle shows what dragging it does.
    addCursorRect(
      NSRect(x: box.minX, y: box.minY, width: box.width, height: box.height), cursor: .openHand)
    let geometry = SelectionGeometry(box: box)
    let reach = hitReach
    for handle in SelectionHandle.allCases {
      let point = geometry.position(of: handle, zoom: viewZoom)
      addCursorRect(
        NSRect(x: point.x - reach, y: point.y - reach, width: reach * 2, height: reach * 2),
        cursor: Self.cursor(for: handle))
    }
  }

  /// The cursor of the selected drawing tool, `nil` to keep the system arrow: a dot in the pen's
  /// color, or a circle the size of the eraser's tip, as the drawing settings choose.
  private var toolCursor: NSCursor? {
    let style = DrawingSettingsStore.shared.settings.cursor
    guard style != .arrow, tool.drawsStrokes || tool.eraserMode != nil else { return nil }
    if style == .hidden { return Self.hiddenCursor }
    let zoom = viewZoom
    if tool.eraserMode != nil {
      return Self.cursor(ringDiameter: max(eraserDiameter * zoom, 6))
    }
    let color = NSColor(
      srgbRed: pen.color[0], green: pen.color[1], blue: pen.color[2], alpha: max(pen.color[3], 0.6))
    return Self.cursor(dotDiameter: min(max(pen.width * zoom, 5), 32), color: color)
  }

  /// The system cursor of a tool that does not draw, as Xournal++ shows one per tool: a hand
  /// to scroll, an I-beam for text, up and down arrows for vertical space, a crosshair to
  /// place or frame something; `nil` keeps the arrow.
  private static func systemCursor(for tool: DrawingTool) -> NSCursor? {
    switch tool {
    case .hand: .openHand
    case .text, .selectText: .iBeam
    case .verticalSpace: .resizeUpDown
    case .selectRectangle, .selectLasso, .latex, .image: .crosshair
    default: nil
    }
  }

  private static let hiddenCursor = NSCursor(
    image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)

  /// A filled dot with a thin white edge, so it shows on dark ink and on paper.
  private static func cursor(dotDiameter: Double, color: NSColor) -> NSCursor {
    let size = dotDiameter + 4
    let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
      let dot = rect.insetBy(dx: 2, dy: 2)
      NSColor.white.withAlphaComponent(0.9).setStroke()
      color.setFill()
      let path = NSBezierPath(ovalIn: dot)
      path.lineWidth = 1.5
      path.fill()
      path.stroke()
      return true
    }
    return NSCursor(image: image, hotSpot: NSPoint(x: size / 2, y: size / 2))
  }

  /// A hollow circle drawn dark inside white, so it shows on any page.
  private static func cursor(ringDiameter: Double) -> NSCursor {
    let size = min(ringDiameter, 128) + 4
    let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
      let ring = rect.insetBy(dx: 2, dy: 2)
      for (color, width) in [(NSColor.white, 3.0), (NSColor.black, 1.2)] {
        color.setStroke()
        let path = NSBezierPath(ovalIn: ring)
        path.lineWidth = width
        path.stroke()
      }
      return true
    }
    return NSCursor(image: image, hotSpot: NSPoint(x: size / 2, y: size / 2))
  }

  /// The cursor over a selection handle.
  private static func cursor(for handle: SelectionHandle) -> NSCursor {
    switch handle {
    case .topLeft: .frameResize(position: .topLeft, directions: .all)
    case .top: .frameResize(position: .top, directions: .all)
    case .topRight: .frameResize(position: .topRight, directions: .all)
    case .right: .frameResize(position: .right, directions: .all)
    case .bottomRight: .frameResize(position: .bottomRight, directions: .all)
    case .bottom: .frameResize(position: .bottom, directions: .all)
    case .bottomLeft: .frameResize(position: .bottomLeft, directions: .all)
    case .left: .frameResize(position: .left, directions: .all)
    case .rotate: .crosshair
    }
  }

  /// The address of the linked text box or picture under a point, the top one first.
  private func objectLink(at location: CGPoint) -> URL? {
    if let box = textBoxes.last(where: { $0.frame.contains(location) && $0.link != nil }) {
      return ObjectLink.url(for: box.link)
    }
    return ObjectLink.url(
      for: images.last(where: { $0.rect.contains(location) && $0.link != nil })?.link)
  }

  /// Frames the selected picture and draws a handle on each corner.
  private func drawSelectedImage(in context: CGContext) {
    guard let selected = displayedImages.first(where: { $0.id == selectedImage }) else { return }
    let zoom = viewZoom
    context.saveGState()
    context.setStrokeColor(NSColor.controlAccentColor.cgColor)
    context.setLineWidth(1 / zoom)
    context.stroke(selected.rect)
    context.setFillColor(NSColor.white.cgColor)
    let size = 8 / zoom
    for corner in ImageCorner.allCases {
      let point = selected.position(of: corner)
      let rect = CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)
      context.fill(rect)
      context.stroke(rect)
    }
    context.restoreGState()
  }

  // Delete and Backspace remove the selection, as they would a selected file in Finder; the
  // arrow keys nudge it, one undo step each; Escape ends the spline being placed, then clears
  // the selection.
  override func keyDown(with event: NSEvent) {
    let deleteKeys: Set<UInt16> = [51, 117]
    let escape: UInt16 = 53
    let plain = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
    let arrows: [UInt16: (x: Double, y: Double)] = [
      123: (-1, 0), 124: (1, 0), 125: (0, 1), 126: (0, -1),
    ]
    let digits = Array("1234567890")
    if event.modifierFlags.intersection([.command, .control]).isEmpty,
      handleSplineKey(event) || handleInstrumentKey(event)
    {
      return
    }
    if plain, event.modifierFlags.intersection(.shift).isEmpty, tool.drawsStrokes,
      let key = event.charactersIgnoringModifiers?.first, let index = digits.firstIndex(of: key)
    {
      onPaletteColor(index)
    } else if plain, deleteKeys.contains(event.keyCode), hasSelection {
      onDelete()
    } else if let direction = arrows[event.keyCode], hasSelection,
      event.modifierFlags.intersection([.command, .control]).isEmpty
    {
      onTransform(
        SelectionGeometry.nudge(
          direction: direction, small: event.modifierFlags.contains(.option),
          large: event.modifierFlags.contains(.shift)))
      // Keeps the nudged selection in view, as Xournal++ does.
      if let box = selectionBounds {
        scrollToVisible(NSRect(x: box.minX, y: box.minY, width: box.width, height: box.height))
      }
    } else if plain, event.keyCode == escape {
      cancelOperation(nil)
    } else if plain, !hasSelection, handleScrollKey(event) {
      return
    } else {
      super.keyDown(with: event)
    }
  }

  /// Xournal++'s scrolling keys that the scroll view does not know: Shift-Up and Shift-Down
  /// show the previous and next page, and H, J, K and L scroll like the arrows. The arrows,
  /// Page Up, Page Down, Space and Shift-Space go on to the scroll view.
  private func handleScrollKey(_ event: NSEvent) -> Bool {
    let shift = event.modifierFlags.contains(.shift)
    if shift, event.keyCode == 125 || event.keyCode == 126 {
      onStepPage(event.keyCode == 125 ? 1 : -1)
      return true
    }
    let letters: [Character: (x: Double, y: Double)] = [
      "h": (-1, 0), "j": (0, 1), "k": (0, -1), "l": (1, 0),
    ]
    guard !shift, let key = event.charactersIgnoringModifiers?.first,
      let direction = letters[key], let scrollView = enclosingScrollView
    else { return false }
    let line = scrollView.verticalLineScroll > 0 ? scrollView.verticalLineScroll * 4 : 40
    pan(byX: -direction.x * line, y: direction.y * line)
    return true
  }

  /// Keys of the spline being placed, as in Xournal++: Return ends it, Delete removes the last
  /// knot, the arrows move it (Shift: 10 points), R and Shift-R turn its tangent and S and
  /// Shift-S scale it (Option: finer steps).
  private func handleSplineKey(_ event: NSEvent) -> Bool {
    // Ignoring the modifiers keeps Shift's case but drops Option, which would turn R into ®.
    guard !splineControls.isEmpty, let key = event.charactersIgnoringModifiers?.first else {
      return false
    }
    let fine = event.modifierFlags.contains(.option)
    let last = splineControls.count - 1
    let step = event.modifierFlags.contains(.shift) ? 10.0 : fine ? 0.25 : 1
    let arrows: [UInt16: (x: Double, y: Double)] = [
      123: (-1, 0), 124: (1, 0), 125: (0, 1), 126: (0, -1),
    ]
    switch event.keyCode {
    case 36, 76:
      finishSpline()
      return true
    case 51, 117:
      splineControls.removeLast()
      showSpline()
      return true
    default:
      break
    }
    if let direction = arrows[event.keyCode] {
      splineControls[last] = splineControls[last].moved(
        byX: direction.x * step, y: direction.y * step)
    } else if key == "r" || key == "R" {
      let angle = (fine ? 1.0 : 15.0) * .pi / 180
      splineControls[last] = splineControls[last].turned(by: key == "r" ? angle : -angle)
    } else if key == "s" || key == "S" {
      let factor = fine ? 1.02 : 1.2
      splineControls[last] = splineControls[last].scaled(by: key == "s" ? factor : 1 / factor)
    } else {
      return false
    }
    showSpline()
    return true
  }

  /// Keys of the set square and the compass, as in Xournal++: the arrows move the instrument
  /// (Shift: along the set square's own axes), R and Shift-R turn the set square, S and
  /// Shift-S scale either (Option: finer steps), M marks the set square's corner on the page.
  private func handleInstrumentKey(_ event: NSEvent) -> Bool {
    // Ignoring the modifiers keeps Shift's case but drops Option, which would turn R into ®.
    guard isCurrentPage, !hasSelection, let key = event.charactersIgnoringModifiers?.first
    else { return false }
    let fine = event.modifierFlags.contains(.option)
    let shift = event.modifierFlags.contains(.shift)
    let step = fine ? 0.5 : 5.0
    let factor = fine ? 1.02 : 1.1
    let arrows: [UInt16: (x: Double, y: Double)] = [
      123: (-1, 0), 124: (1, 0), 125: (0, 1), 126: (0, -1),
    ]
    if showsSetSquare, let square = setSquare {
      if let direction = arrows[event.keyCode] {
        setSquare =
          shift
          ? square.moved(along: direction.x * step, across: direction.y * step)
          : square.moved(byX: direction.x * step, y: direction.y * step)
      } else if key == "r" || key == "R" {
        let angle = (fine ? 1.0 : 15.0) * .pi / 180
        squareRawAngle = square.angle + (key == "r" ? angle : -angle)
        setSquare = square.rotated(to: squareRawAngle)
      } else if key == "s" || key == "S" {
        setSquare = square.scaled(by: key == "s" ? factor : 1 / factor)
      } else if key == "m" {
        squareMark = square.origin
      } else {
        return false
      }
    } else if tool == .compass, let current = compass {
      if let direction = arrows[event.keyCode] {
        compass = Compass(
          center: (current.center.x + direction.x * step, current.center.y + direction.y * step),
          radius: current.radius)
      } else if key == "s" || key == "S" {
        compass = current.scaled(by: key == "s" ? factor : 1 / factor)
      } else {
        return false
      }
    } else {
      return false
    }
    needsDisplay = true
    return true
  }

  /// Scales the set square with a pinch made over it; elsewhere the pinch zooms as usual.
  override func magnify(with event: NSEvent) {
    let location = convert(event.locationInWindow, from: nil)
    guard showsSetSquare, isCurrentPage, let square = setSquare,
      square.contains((Double(location.x), Double(location.y)))
    else {
      super.magnify(with: event)
      return
    }
    setSquare = square.scaled(by: 1 + Double(event.magnification))
    needsDisplay = true
  }

  override func cancelOperation(_ sender: Any?) {
    if !splineControls.isEmpty {
      finishSpline()
    } else if hasSelection {
      selection = []
      selectedObjects = []
      onSelect([], [], false)
    } else {
      super.cancelOperation(sender)
    }
  }

  // MARK: Dropping pictures

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    ImageSource.hasImage(on: sender.draggingPasteboard) ? .copy : []
  }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard let data = ImageSource.image(on: sender.draggingPasteboard) else { return false }
    onDropImage(data, convert(sender.draggingLocation, from: nil))
    return true
  }

  /// What a press at a point grabs on the selection: a handle, or the inside of its box to
  /// move it. Shift keeps adding to the selection instead.
  private func grip(at location: CGPoint, extending: Bool) -> Grip? {
    guard !extending, let box = selectionBounds else { return nil }
    let zoom = viewZoom
    // A picture selected alone is resized by its own corners, which keep its proportions.
    if selectedImage == nil,
      let handle = SelectionGeometry(box: box).handle(
        at: location, tolerance: hitReach, zoom: zoom)
    {
      return .handle(handle)
    }
    let reach = hitReach
    let inside =
      location.x >= box.minX - reach && location.x <= box.maxX + reach
      && location.y >= box.minY - reach && location.y <= box.maxY + reach
    return inside ? .body : nil
  }

  /// The edit the drag in progress would make, `nil` before it moves or for a collapsed box.
  private func pendingEdit() -> SelectionEdit? {
    guard let drag = selectionDrag, let box = selectionBounds else { return nil }
    let geometry = SelectionGeometry(box: box)
    // Option inverts grid snapping for the drag, as Alt does in Xournal++.
    let grid = snapsToGrid != drag.modifiers.contains(.option) ? gridSpacing : nil
    let shift = drag.modifiers.contains(.shift)
    switch drag.grip {
    case .body:
      return geometry.move(
        dx: drag.current.x - drag.start.x, dy: drag.current.y - drag.start.y, gridSpacing: grid)
    case .handle(let handle):
      // Corners keep the proportions unless Shift frees them; Shift or the angle snapping
      // toggle rotates by 15° steps.
      return geometry.edit(
        dragging: handle, from: drag.start, to: drag.current, snapsAngle: snapsAngles || shift,
        keepsAspectRatio: !shift, gridSpacing: grid)
    }
  }

  /// Ends the drag of the selection: a move or transform commits, a press that barely moved
  /// falls back to a tap.
  private func finishSelectionDrag(extending: Bool) {
    guard let drag = selectionDrag else { return }
    let moved = hypot(drag.current.x - drag.start.x, drag.current.y - drag.start.y) > tapSlop
    let edit = pendingEdit()
    selectionDrag = nil
    needsDisplay = true
    if case .body = drag.grip, !moved {
      finishSelection(extending: extending)
      return
    }
    selectionPath = nil
    if let edit { onTransform(edit) }
  }

  /// Turns the finished selection gesture into what it picks: a tap hits the topmost element,
  /// a drag selects what the rectangle touches (the object tool drags a rectangle too) or what
  /// lies inside the outline, and an empty result clears the selection.
  private func finishSelection(extending: Bool) {
    guard let path = selectionPath, let start = path.first, let end = path.last else { return }
    selectionPath = nil
    needsDisplay = true
    let isTap = path.allSatisfy { hypot($0.x - start.x, $0.y - start.y) <= tapSlop }
    var strokes: Set<StrokeReference> = []
    var objects: Set<PageObject> = []
    if isTap {
      if let hit = hit(at: start) { (strokes, objects) = Self.split([hit]) }
    } else if gestureTool == .selectRectangle || gestureTool == .selectObject {
      let far = Self.beyondPage
      let width = Double(pageSize.width)
      let height = Double(pageSize.height)
      // A side dragged onto the page's edge reaches past it, as in Xournal++, so ink drawn
      // off the edge is caught too.
      let box = StrokeBounds(
        minX: min(start.x, end.x) <= 0 ? -far : min(start.x, end.x),
        minY: min(start.y, end.y) <= 0 ? -far : min(start.y, end.y),
        maxX: max(start.x, end.x) >= width ? width + far : max(start.x, end.x),
        maxY: max(start.y, end.y) >= height ? height + far : max(start.y, end.y))
      strokes = HitTesting.strokes(in: box, of: layers)
      objects = HitTesting.objects(in: box, of: objectFrames)
    } else if gestureTool == .selectLasso {
      let lasso = path.map { point in
        let x = Double(point.x)
        let y = Double(point.y)
        let width = Double(pageSize.width)
        let height = Double(pageSize.height)
        return (
          x: x <= 0 ? -Self.beyondPage : x >= width ? width + Self.beyondPage : x,
          y: y <= 0 ? -Self.beyondPage : y >= height ? height + Self.beyondPage : y
        )
      }
      strokes = HitTesting.strokes(inLasso: lasso, of: layers)
      objects = HitTesting.objects(inLasso: lasso, of: objectFrames)
    }
    if !extending {
      selection = strokes
      selectedObjects = objects
    }
    onSelect(strokes, objects, extending)
  }

  /// The active layer's strokes as the space gesture in progress would leave them.
  private func spaced(_ strokes: [Stroke]) -> [Stroke] {
    guard let drag = spaceDrag else { return strokes }
    return VerticalSpace.shifted(
      strokes, at: drag.start, by: drag.current - drag.start, above: drag.above)
  }

  /// The text boxes as the space gesture in progress would leave them.
  private func spaced(_ boxes: [TextBox]) -> [TextBox] {
    guard let drag = spaceDrag else { return boxes }
    return VerticalSpace.shifted(
      boxes, at: drag.start, by: drag.current - drag.start, above: drag.above)
  }

  /// The pictures as the space gesture in progress would leave them.
  private func spaced(_ images: [PageImage]) -> [PageImage] {
    guard let drag = spaceDrag else { return images }
    return VerticalSpace.shifted(
      images, at: drag.start, by: drag.current - drag.start, above: drag.above)
  }

  /// The formulas as the space gesture in progress would leave them.
  private func spaced(_ formulas: [PageFormula]) -> [PageFormula] {
    guard let drag = spaceDrag else { return formulas }
    return VerticalSpace.shifted(
      formulas, at: drag.start, by: drag.current - drag.start, above: drag.above)
  }

  /// Shades the band the space gesture opens or closes, between the press and the pointer.
  private func drawSpaceDrag(in context: CGContext) {
    guard let drag = spaceDrag, drag.current != drag.start else { return }
    context.saveGState()
    context.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor)
    context.fill(
      CGRect(
        x: 0, y: min(drag.start, drag.current), width: pageSize.width,
        height: abs(drag.current - drag.start)))
    context.setStrokeColor(NSColor.controlAccentColor.cgColor)
    context.setLineWidth(1)
    context.setLineDash(phase: 0, lengths: [4, 3])
    context.move(to: CGPoint(x: 0, y: drag.start))
    context.addLine(to: CGPoint(x: pageSize.width, y: drag.start))
    context.strokePath()
    context.restoreGState()
  }

  /// Outlines the selected strokes and draws the selection gesture in progress.
  private func drawSelection(in context: CGContext) {
    context.saveGState()
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setStrokeColor(NSColor.controlAccentColor.withAlphaComponent(0.35).cgColor)
    for layer in layers where layer.isVisible {
      for index in layer.strokes.indices
      where selection.contains(StrokeReference(layerID: layer.id, index: index)) {
        let stroke = layer.strokes[index]
        guard let first = stroke.points.first else { continue }
        context.setLineWidth(stroke.pen.width + 6)
        context.move(to: CGPoint(x: first.x, y: first.y))
        for point in stroke.points.dropFirst() {
          context.addLine(to: CGPoint(x: point.x, y: point.y))
        }
        if stroke.points.count == 1 { context.addLine(to: CGPoint(x: first.x, y: first.y)) }
        context.strokePath()
      }
    }
    context.setStrokeColor(NSColor.controlAccentColor.cgColor)
    let zoom = viewZoom
    context.setLineWidth(1 / zoom)
    for entry in objectFrames where selectedObjects.contains(entry.object) {
      context.stroke(entry.frame.standardized.insetBy(dx: -2 / zoom, dy: -2 / zoom))
    }
    context.setLineDash(phase: 0, lengths: [4 / zoom, 3 / zoom])
    if let box = selectionBounds, selectedImage == nil || pendingEdit() != nil {
      let geometry = SelectionGeometry(box: box)
      let edit = pendingEdit()
      if let edit {
        drawPreview(of: edit, geometry: geometry, in: context)
      } else {
        context.stroke(CGRect(x: box.minX, y: box.minY, width: box.width, height: box.height))
        drawHandles(of: geometry, in: context)
      }
    }
    if selectionDrag == nil, let path = selectionPath, let first = path.first,
      let last = path.last
    {
      if gestureTool == .selectRectangle || gestureTool == .selectObject {
        context.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.1).cgColor)
        let rect = CGRect(
          x: min(first.x, last.x), y: min(first.y, last.y), width: abs(last.x - first.x),
          height: abs(last.y - first.y))
        context.fill(rect)
        context.stroke(rect)
      } else if gestureTool == .selectLasso {
        context.addLines(between: path)
        context.strokePath()
      }
    }
    context.restoreGState()
  }

  /// Draws the selected strokes where a drag would leave them, with the box that holds them.
  private func drawPreview(
    of edit: SelectionEdit, geometry: SelectionGeometry, in context: CGContext
  ) {
    let transform = geometry.transform(for: edit)
    let moved = layers.filter(\.isVisible).flatMap { layer in
      layer.strokes.indices.filter {
        selection.contains(StrokeReference(layerID: layer.id, index: $0))
      }.map { layer.strokes[$0].transformed(by: transform) }
    }
    context.saveGState()
    context.setAlpha(0.6)
    StrokeRenderer.draw(moved, in: context, dirtyRect: bounds, whiteout: whiteoutColor)
    context.restoreGState()
    for entry in objectFrames where selectedObjects.contains(entry.object) {
      context.stroke(entry.frame.standardized.transformed(by: transform))
    }
    let box = geometry.box
    let corners = [
      (box.minX, box.minY), (box.maxX, box.minY), (box.maxX, box.maxY), (box.minX, box.maxY),
    ].map { transform.apply(x: $0.0, y: $0.1) }
    context.addLines(between: corners.map { CGPoint(x: $0.x, y: $0.y) })
    context.closePath()
    context.strokePath()
  }

  /// Draws the eight resize handles and the rotation handle on its stem.
  private func drawHandles(of geometry: SelectionGeometry, in context: CGContext) {
    let zoom = viewZoom
    let size = 8 / zoom
    context.saveGState()
    context.setLineDash(phase: 0, lengths: [])
    context.setLineWidth(1 / zoom)
    let top = geometry.position(of: .top)
    let rotate = geometry.position(of: .rotate, zoom: zoom)
    context.move(to: top)
    context.addLine(to: rotate)
    context.strokePath()
    context.setFillColor(NSColor.white.cgColor)
    for handle in SelectionHandle.allCases {
      let point = geometry.position(of: handle, zoom: zoom)
      let rect = CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)
      if handle == .rotate {
        context.fillEllipse(in: rect)
        context.strokeEllipse(in: rect)
      } else {
        context.fill(rect)
        context.stroke(rect)
      }
    }
    context.restoreGState()
  }

  /// The event's position and time as a point with full pressure, for shape tools.
  private func shapePoint(_ event: NSEvent, snapped: Bool = true) -> StrokePoint {
    let location = convert(event.locationInWindow, from: nil)
    let point = StrokePoint(x: location.x, y: location.y, time: event.timestamp - strokeStart)
    return snapped && gridActive(event)
      ? Snapping.snapToGrid(point, spacing: gridSpacing, tolerance: SnappingDefaults.gridTolerance)
      : point
  }

  /// Whether grid snapping applies to this event: the setting, reversed while Command is held.
  private func gridActive(_ event: NSEvent) -> Bool {
    snapsToGrid != event.modifierFlags.contains(.command)
  }

  /// Turns `point` around `anchor` onto the nearest 15° step when it is within the rotation
  /// tolerance of it.
  private func snapAngle(_ point: StrokePoint, around anchor: StrokePoint) -> StrokePoint {
    let angle = atan2(point.y - anchor.y, point.x - anchor.x)
    let snapped = Snapping.snapAngle(angle, tolerance: SnappingDefaults.angleTolerance)
    return snapped == angle ? point : Snapping.snapAngle(point, around: anchor)
  }

  /// Shows the spline being placed.
  private func showSpline() {
    stroke = ShapeBuilder.spline(knots: splineControls, pen: pen)
    needsDisplay = true
  }

  /// Hands a recognizer stroke to the page, as the shape it resembles if any; a line may
  /// join the lines recognized just before into a polygon or an arrow, which replaces them.
  private func recognize(_ drawn: Stroke) {
    // Only strokes still on the page, as drawn, can be joined: an undo or an erasure since
    // breaks the chain.
    let recent = recognizedStrokes.filter { strokes.contains($0) }
    let spacing = SnappingDefaults.snapsRecognizedShapes ? gridSpacing : nil
    guard
      let clean = ShapeRecognizer.recognize(drawn, after: recent, gridSpacing: spacing)
    else {
      recognizedStrokes = []
      commit(drawn)
      return
    }
    if clean.replacing > 0 {
      let replaced = Array(recent.suffix(clean.replacing))
      strokes.removeAll { replaced.contains($0) }
      strokes.append(clean.stroke)
      onReplaceStrokes(replaced, clean.stroke)
      recognizedStrokes = []
    } else {
      commit(clean.stroke)
      recognizedStrokes =
        clean.shape == .line
        ? Array((recent + [clean.stroke]).suffix(ShapeRecognizer.maximumJoinedStrokes)) : []
    }
  }

  /// Whether a press of a drawing tool at `location` grabs the set square or draws along it.
  private func squareCatches(_ location: CGPoint, tool: DrawingTool) -> Bool {
    guard showsSetSquare, isCurrentPage, let square = setSquare,
      [.pen, .highlighter, .whiteout, .recognizer].contains(tool)
    else { return false }
    let spot = (x: Double(location.x), y: Double(location.y))
    return square.nearestEdge(to: spot, tolerance: grabDistance) != nil || square.contains(spot)
  }

  /// The color whiteout paints on this page: its paper's.
  private var whiteoutColor: [Double] { background.whiteoutColor(showsPDF: pdfPage != nil) }

  /// The snapping grid's spacing: the paper's own on grid and dot paper, so the grids match.
  private var gridSpacing: Double {
    Snapping.gridSpacing(for: background, showsPDF: pdfPage != nil)
  }

  /// Commits the spline being placed, if it has two distinct points.
  private func finishSpline() {
    if let finished = ShapeBuilder.spline(knots: splineControls, pen: pen) {
      commit(finished)
    }
    splineControls = []
    stroke = nil
    needsDisplay = true
  }

  /// Adds a finished stroke to the page; until the owner's update lands it stays drawn here
  /// so the ink never blinks.
  private func commit(_ finished: Stroke) {
    strokes.append(finished)
    onStroke(finished)
  }

  private func move(_ event: NSEvent) {
    guard event.buttonNumber == activeButton, !ignoringGesture else { return }
    if leadingEventsLeft > 0 {
      leadingEventsLeft -= 1
      return
    }
    if gestureTool == .image {
      imageToolDrag?.current = convert(event.locationInWindow, from: nil)
      needsDisplay = true
      return
    }
    if gestureTool == .text || gestureTool == .latex { return }
    if let drag = handDrag {
      let now = event.locationInWindow
      pan(byX: now.x - drag.lastInWindow.x, y: now.y - drag.lastInWindow.y)
      handDrag?.lastInWindow = now
      return
    }
    if let start = selectionStart {
      if !selectionIsClick {
        onSelectText(
          .drag(
            start, convert(event.locationInWindow, from: nil),
            rectangle: event.modifierFlags.contains(.option)))
      }
      return
    }
    if let mode = erasing {
      onEraseStart()
      let location = convert(event.locationInWindow, from: nil)
      erase(mode: mode, to: (location.x, location.y))
      return
    }
    if gestureTool == .laser {
      pointLaser(at: convert(event.locationInWindow, from: nil))
      return
    }
    if instrument != nil {
      dragInstrument(event)
      return
    }
    if spaceDrag != nil {
      spaceDrag?.current = Double(convert(event.locationInWindow, from: nil).y)
      spaceDrag?.above = event.modifierFlags.contains(.option)
      needsDisplay = true
      return
    }
    if imageDrag != nil {
      imageDrag?.current = convert(event.locationInWindow, from: nil)
      imageDrag?.free = event.modifierFlags.contains(.option)
      needsDisplay = true
      return
    }
    if selectionDrag != nil {
      selectionDrag?.current = convert(event.locationInWindow, from: nil)
      selectionDrag?.modifiers = event.modifierFlags
      needsDisplay = true
      return
    }
    if selectionPath != nil {
      selectionPath?.append(convert(event.locationInWindow, from: nil))
      needsDisplay = true
      return
    }
    if let anchor = shapeAnchor, case .shape(let kind) = gestureTool {
      let flags = event.modifierFlags
      var end = shapePoint(event)
      switch kind {
      case .rectangle, .ellipse, .axes:
        // Shift keeps a square or a circle, Option draws from the center, as in Keynote.
        let frame = ShapeBuilder.frame(
          from: anchor, to: end, square: flags.contains(.shift),
          fromCenter: flags.contains(.option))
        stroke = ShapeBuilder.stroke(kind, from: frame.start, to: frame.end, pen: pen)
      case .line, .arrow, .doubleArrow:
        // Shift forces 15° steps; the snapping setting only pulls directions close to a step.
        // With the grid on too, the grid wins as both cannot hold at once.
        if flags.contains(.shift) {
          end = Snapping.snapAngle(end, around: anchor)
        } else if snapsAngles, !gridActive(event) {
          end = snapAngle(end, around: anchor)
        }
        stroke = ShapeBuilder.stroke(kind, from: anchor, to: end, pen: pen)
      }
      needsDisplay = true
      return
    }
    if gestureTool == .spline {
      if settingTangent, let knot = splineControls.last {
        let point = shapePoint(event, snapped: false)
        let tangent = (x: point.x - knot.point.x, y: point.y - knot.point.y)
        // A click that barely moves keeps the smooth direction.
        if hypot(tangent.x, tangent.y) > tapSlop {
          splineControls[splineControls.count - 1].tangent = tangent
          showSpline()
        }
      }
      return
    }
    add(event)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    // The frame grows with the zoom while the bounds stay the page, so their ratio is the zoom.
    let zoom = pageSize.width > 0 ? frame.width / pageSize.width : 1
    let size = PageSize(width: pageSize.width, height: pageSize.height)
    BackgroundRenderer.drawPaper(
      background, pdfPage: pdfPage, size: size, in: context, zoom: zoom, dirtyRect: dirtyRect)
    if snapsToGrid { drawGrid(in: context, dirtyRect: dirtyRect) }
    HighlightRenderer.draw(highlights, in: context)
    ImageRenderer.draw(spaced(displayedImages), source: imageSource, in: context)
    FormulaRenderer.draw(spaced(formulas), source: formulaSource, in: context)
    if !textSelection.isEmpty {
      context.setFillColor(NSColor.selectedTextBackgroundColor.withAlphaComponent(0.4).cgColor)
      context.fill(textSelection)
    }
    // Each stroke carries its own style, so every layer is drawn with its strokes' pens.
    let whiteout = whiteoutColor
    StrokeRenderer.draw(strokesBelow, in: context, dirtyRect: dirtyRect, whiteout: whiteout)
    StrokeRenderer.draw(spaced(strokes), in: context, dirtyRect: dirtyRect, whiteout: whiteout)
    StrokeRenderer.draw(strokesAbove, in: context, dirtyRect: dirtyRect, whiteout: whiteout)
    TextRenderer.draw(spaced(textBoxes.filter { $0.id != editing?.box.id }), in: context)
    if let drag = imageToolDrag {
      let zoom = viewZoom
      context.setStrokeColor(NSColor.controlAccentColor.cgColor)
      context.setLineWidth(1 / zoom)
      context.setLineDash(phase: 0, lengths: [4 / zoom, 3 / zoom])
      context.stroke(
        CGRect(
          x: min(drag.start.x, drag.current.x), y: min(drag.start.y, drag.current.y),
          width: abs(drag.current.x - drag.start.x), height: abs(drag.current.y - drag.start.y)))
      context.setLineDash(phase: 0, lengths: [])
    }
    if !matches.isEmpty {
      context.setFillColor(NSColor.systemYellow.withAlphaComponent(0.4).cgColor)
      for rect in matches where rect.intersects(dirtyRect) { context.fill(rect) }
    }
    if let stroke {
      StrokeRenderer.draw([stroke], in: context, dirtyRect: dirtyRect, whiteout: whiteout)
    }
    drawSelectedImage(in: context)
    drawSelection(in: context)
    drawSpaceDrag(in: context)
    drawInstruments(in: context)
    laser.draw(at: ProcessInfo.processInfo.systemUptime, in: context)
  }

  private func end(_ event: NSEvent) {
    guard event.buttonNumber == activeButton else { return }
    activeButton = nil
    if ignoringGesture {
      ignoringGesture = false
      return
    }
    if gestureTool == .image, let drag = imageToolDrag {
      imageToolDrag = nil
      needsDisplay = true
      let end = convert(event.locationInWindow, from: nil)
      let area = CGRect(
        x: min(drag.start.x, end.x), y: min(drag.start.y, end.y),
        width: abs(end.x - drag.start.x), height: abs(end.y - drag.start.y))
      let dragged = hypot(end.x - drag.start.x, end.y - drag.start.y) > tapSlop
      // The file panel runs a modal loop, so it opens once this release is handled.
      DispatchQueue.main.async { [weak self] in
        self?.onImageTool(
          dragged ? CGPoint(x: area.midX, y: area.midY) : drag.start, dragged ? area : nil)
      }
      return
    }
    if gestureTool == .text || gestureTool == .latex { return }
    if let drag = handDrag {
      handDrag = nil
      NSCursor.pop()
      let now = event.locationInWindow
      let moved = hypot(now.x - drag.startInWindow.x, now.y - drag.startInWindow.y)
      if moved <= tapSlop { _ = followLink(at: drag.start) }
      return
    }
    if selectionStart != nil {
      selectionStart = nil
      return
    }
    if erasing != nil {
      erasing = nil
      onEraseEnd()
      return
    }
    if gestureTool == .laser { return }
    if let drag = spaceDrag {
      spaceDrag = nil
      needsDisplay = true
      // Barely moving changes nothing, so a stray click leaves the page alone.
      let amount = drag.current - drag.start
      if abs(amount) >= tapSlop { onInsertSpace(drag.start, amount, drag.above) }
      return
    }
    if let drag = imageDrag {
      imageDrag = nil
      needsDisplay = true
      if let rect = draggedRect(drag), rect != drag.original { onChangeImage(drag.id, rect) }
      return
    }
    if selectionDrag != nil {
      finishSelectionDrag(extending: event.modifierFlags.contains(.shift))
      return
    }
    if selectionPath != nil {
      finishSelection(extending: event.modifierFlags.contains(.shift))
      return
    }
    if gestureTool == .spline {
      settingTangent = false
      return
    }
    if instrument != nil {
      endInstrument()
      return
    }
    if shapeAnchor != nil {
      shapeAnchor = nil
      if let finished = stroke { commit(finished) }
      stroke = nil
      needsDisplay = true
      return
    }
    // The release event is not added: a pen reports zero pressure as it lifts, which would
    // end every stroke on a hairline.
    if let finished = stroke, !finished.isEmpty,
      !DrawingSettingsStore.shared.settings.drops(finished)
    {
      if gestureTool == .recognizer {
        recognize(finished)
      } else {
        commit(finished)
      }
    }
    stroke = nil
    needsDisplay = true
  }

  override func pressureChange(with event: NSEvent) {
    guard stroke != nil, !isTabletEvent(event) else { return }
    trackpadPressure = Double(event.pressure)
  }

  /// Follows the pen's end through event monitors, not through `tabletProximity(with:)`.
  ///
  /// AppKit sends proximity events along the responder chain like mouse-moved events, and
  /// this view sits inside a SwiftUI hosting view without being first responder, so it would
  /// miss them. The local monitor sees them whichever view is first responder; the global one
  /// sees those that arrive while another app is active, so a pen flipped before the first
  /// click into this window is still known.
  /// Makes this page the keyboard target when the window has none or another page has it, so
  /// Edit commands and the Delete key act on the current page, also after Go > Next Page. A
  /// text field or text box being edited keeps the keyboard.
  private func takeKeyboardFromOtherPage() {
    DispatchQueue.main.async { [weak self] in
      guard let self, let window = self.window, self.isCurrentPage else { return }
      let responder = window.firstResponder
      guard
        responder === window || responder == nil
          || (responder is StrokeInputView && responder !== self)
      else { return }
      window.makeFirstResponder(self)
    }
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    removeProximityMonitors()
    if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
    closeObserver = nil
    guard let window else { return }
    // The current page takes the keyboard when the window opens, so Edit > Select All, Paste
    // and the Delete key work before the first click.
    if isCurrentPage { takeKeyboardFromOtherPage() }
    // A window closing with an edit open commits it before the view is torn down.
    closeObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification, object: window, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.endTextEditing() }
    }
    localProximityMonitor = NSEvent.addLocalMonitorForEvents(matching: .tabletProximity) {
      [weak self] event in
      self?.track(event)
      return event
    }
    globalProximityMonitor = NSEvent.addGlobalMonitorForEvents(matching: .tabletProximity) {
      [weak self] event in
      self?.track(event)
    }
  }

  deinit {
    removeProximityMonitors()
  }

  private func removeProximityMonitors() {
    for monitor in [localProximityMonitor, globalProximityMonitor] {
      if let monitor { NSEvent.removeMonitor(monitor) }
    }
    localProximityMonitor = nil
    globalProximityMonitor = nil
    tabletDevice = nil
  }

  /// Records which end of the pen is near the tablet, or none once it leaves.
  private func track(_ event: NSEvent) {
    guard event.isEnteringProximity else {
      tabletDevice = nil
      return
    }
    tabletDevice = event.pointingDeviceType == .eraser ? .eraser : .pen
  }

  /// Draws the snapping grid under the ink.
  private func drawGrid(in context: CGContext, dirtyRect: NSRect) {
    let spacing = gridSpacing
    // A fine paper lattice seen from afar would be a smear of lines, as the paper itself skips.
    guard spacing * viewZoom >= 2 else { return }
    context.saveGState()
    context.setStrokeColor(NSColor.systemBlue.withAlphaComponent(0.25).cgColor)
    context.setLineWidth(0.5)
    var x = (dirtyRect.minX / spacing).rounded(.down) * spacing
    while x <= dirtyRect.maxX {
      context.move(to: CGPoint(x: x, y: dirtyRect.minY))
      context.addLine(to: CGPoint(x: x, y: dirtyRect.maxY))
      x += spacing
    }
    var y = (dirtyRect.minY / spacing).rounded(.down) * spacing
    while y <= dirtyRect.maxY {
      context.move(to: CGPoint(x: dirtyRect.minX, y: y))
      context.addLine(to: CGPoint(x: dirtyRect.maxX, y: y))
      y += spacing
    }
    context.strokePath()
    context.restoreGState()
  }

  /// Draws the set square and the compass over the ink; neither is ever saved.
  private func drawInstruments(in context: CGContext) {
    guard isCurrentPage else { return }
    context.saveGState()
    if showsSetSquare, let square = setSquare {
      let corners = square.vertices
      context.move(to: CGPoint(x: corners[0].x, y: corners[0].y))
      context.addLine(to: CGPoint(x: corners[1].x, y: corners[1].y))
      context.addLine(to: CGPoint(x: corners[2].x, y: corners[2].y))
      context.closePath()
      context.setFillColor(NSColor.systemTeal.withAlphaComponent(0.18).cgColor)
      context.setStrokeColor(NSColor.systemTeal.cgColor)
      context.setLineWidth(1)
      context.drawPath(using: .fillStroke)
      context.setLineWidth(0.5)
      for mark in square.marks {
        context.move(to: CGPoint(x: mark.start.x, y: mark.start.y))
        context.addLine(to: CGPoint(x: mark.end.x, y: mark.end.y))
      }
      if let mark = squareMark {
        context.move(to: CGPoint(x: mark.x - 4, y: mark.y - 4))
        context.addLine(to: CGPoint(x: mark.x + 4, y: mark.y + 4))
        context.move(to: CGPoint(x: mark.x - 4, y: mark.y + 4))
        context.addLine(to: CGPoint(x: mark.x + 4, y: mark.y - 4))
      }
      context.strokePath()
    }
    if tool == .compass, let compass {
      context.setStrokeColor(NSColor.systemOrange.cgColor)
      context.setLineWidth(1)
      context.setLineDash(phase: 0, lengths: [4, 4])
      context.strokeEllipse(
        in: CGRect(
          x: compass.center.x - compass.radius, y: compass.center.y - compass.radius,
          width: compass.radius * 2, height: compass.radius * 2))
      context.setLineDash(phase: 0, lengths: [])
      let needle = compass.center
      context.move(to: CGPoint(x: needle.x - 5, y: needle.y))
      context.addLine(to: CGPoint(x: needle.x + 5, y: needle.y))
      context.move(to: CGPoint(x: needle.x, y: needle.y - 5))
      context.addLine(to: CGPoint(x: needle.x, y: needle.y + 5))
      context.strokePath()
    }
    context.restoreGState()
  }

  /// Decides what a press does with the set square or the compass: move it, draw along it,
  /// or (compass only) set a new one.
  private func beginInstrument(at location: CGPoint, event: NSEvent) {
    let spot: (x: Double, y: Double) = (Double(location.x), Double(location.y))
    if gestureTool != .compass, let square = setSquare {
      if let edge = square.nearestEdge(to: spot, tolerance: grabDistance) {
        instrument = .drawingAlong(edge)
        shapeAnchor = shapePoint(event, snapped: false)
      } else if square.contains(spot) {
        instrument = .movingSquare(last: location)
      }
    } else {
      let fromCenter = compass.map { hypot(location.x - $0.center.x, location.y - $0.center.y) }
      if let current = compass, current.isOnCircle(spot, tolerance: grabDistance) {
        let angle = current.angle(of: spot)
        instrument = .drawingArc(start: angle, current: angle)
      } else if compass != nil, let fromCenter, fromCenter <= grabDistance {
        instrument = .movingCompass(last: location)
      } else if let current = compass, let fromCenter, fromCenter < current.radius {
        // Inside the circle the pencil draws along a radius, as Xournal++'s compass does.
        instrument = .drawingRadial
        shapeAnchor = shapePoint(event, snapped: false)
      } else {
        compass = Compass(center: spot, radius: 0)
        instrument = .settingCompass
      }
    }
    needsDisplay = true
  }

  private func dragInstrument(_ event: NSEvent) {
    let location = convert(event.locationInWindow, from: nil)
    switch instrument {
    case .movingSquare(let last):
      setSquare = setSquare?.moved(byX: location.x - last.x, y: location.y - last.y)
      instrument = .movingSquare(last: location)
    case .drawingAlong(let edge):
      if let anchor = shapeAnchor {
        stroke = SetSquare.stroke(
          along: edge, from: anchor, to: shapePoint(event, snapped: false),
          pen: pen)
      }
    case .settingCompass:
      if var current = compass {
        current.radius = hypot(location.x - current.center.x, location.y - current.center.y)
        compass = current
      }
    case .movingCompass(let last):
      if var current = compass {
        current.center = (
          current.center.x + location.x - last.x, current.center.y + location.y - last.y
        )
        compass = current
      }
      instrument = .movingCompass(last: location)
    case .drawingRadial:
      if let anchor = shapeAnchor, let current = compass {
        stroke = current.radialStroke(
          from: anchor, to: shapePoint(event, snapped: false), pen: pen)
      }
    case .drawingArc(let start, let previous):
      guard let current = compass else { return }
      let angle = Compass.unwrapped(
        current.angle(of: (location.x, location.y)), after: previous)
      instrument = .drawingArc(start: start, current: angle)
      stroke = current.arc(
        from: start, to: angle, duration: event.timestamp - strokeStart, pen: pen)
    case nil:
      return
    }
    needsDisplay = true
  }

  private func endInstrument() {
    if let finished = stroke { commit(finished) }
    stroke = nil
    shapeAnchor = nil
    instrument = nil
    needsDisplay = true
  }

  /// Turns the set square by the trackpad's rotation gesture, in 15° steps when angle
  /// snapping is on. The page turned on becomes the current one, which shows its square.
  override func rotate(with event: NSEvent) {
    guard showsSetSquare, let square = setSquare else {
      super.rotate(with: event)
      return
    }
    onPress()
    // AppKit's rotation is counterclockwise in degrees; the page's y axis points down.
    // The unsnapped angle accumulates apart, so small gesture steps are not swallowed by
    // rounding.
    squareRawAngle -= Double(event.rotation) * .pi / 180
    setSquare = square.rotated(to: squareRawAngle, snapped: snapsAngles)
    needsDisplay = true
  }

  /// Moves the laser dot and starts the timer that fades its trail.
  private func pointLaser(at location: CGPoint) {
    let now = ProcessInfo.processInfo.systemUptime
    // The look is read when a new trail starts, so changing a setting never alters a trail
    // that is fading.
    if laser.trail.isEmpty { laser = DrawingSettingsStore.shared.laser.makePointer() }
    let before = laserBounds()
    laser.move(to: .init(x: location.x, y: location.y, time: now))
    setNeedsDisplay(before.union(laserBounds()))
    guard laserTimer == nil else { return }
    laserTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) {
      [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        let area = self.laserBounds()
        self.laser.forget(before: ProcessInfo.processInfo.systemUptime)
        self.setNeedsDisplay(area)
        if self.laser.trail.isEmpty {
          self.laserTimer?.invalidate()
          self.laserTimer = nil
        }
      }
    }
  }

  /// The region the laser's trail and dot cover.
  private func laserBounds() -> CGRect {
    guard let first = laser.trail.first else { return .zero }
    var box = CGRect(x: first.x, y: first.y, width: 0, height: 0)
    for sample in laser.trail {
      box = box.union(CGRect(x: sample.x, y: sample.y, width: 0, height: 0))
    }
    return box.insetBy(dx: -laser.radius - 2, dy: -laser.radius - 2)
  }

  /// Moves the eraser tip to a new position, erasing what it sweeps over.
  private func erase(mode: Eraser.Mode, to position: (x: Double, y: Double)) {
    let eraser = Eraser(mode: mode, radius: eraserRadius)
    let remaining = eraser.erase(strokes, from: eraserPosition, to: position)
    eraserPosition = position
    if remaining != strokes {
      strokes = remaining
      onErase(remaining)
    }
  }

  /// Adds the event's position, pressure, tilt and time to the stroke being drawn.
  private func add(_ event: NSEvent) {
    guard stroke != nil else { return }
    let location = convert(event.locationInWindow, from: nil)
    let isTablet = isTabletEvent(event)
    let pressure: Double
    if isTablet {
      pressure = Double(event.pressure)
    } else {
      // A mouse reports 1 while its button is down; a Force Touch trackpad reports its force
      // through pressure events, not on the drag events themselves.
      pressure = trackpadPressure ?? 1
    }
    let settings = DrawingSettingsStore.shared.settings
    var point = StrokePoint(
      x: location.x,
      y: location.y,
      pressure: settings.adjustedPressure(pressure),
      tiltX: isTablet ? event.tilt.x : 0,
      tiltY: isTablet ? event.tilt.y : 0,
      time: event.timestamp - strokeStart
    )
    // A point inside the dead zone is noise; the first one always starts the stroke.
    guard settings.keeps(point, after: rawPoints.last) else { return }
    rawPoints.append(point)
    if rawPoints.count > 64 { rawPoints.removeFirst(rawPoints.count - 64) }
    point = settings.smoothed(rawPoints) ?? point
    stroke?.append(point)
    invalidateTail()
    onSample(
      InputSample(
        device: isTablet ? (tabletDevice ?? .pen) : .pointer,
        point: point,
        pointCount: stroke?.points.count ?? 0
      )
    )
  }

  /// Redraws the part of the page the latest point changed.
  ///
  /// A spline segment depends on its neighbors, so the last few points can move when a new one
  /// arrives; the region covers them and the pen's width. A lone point has no tail to cover.
  private func invalidateTail() {
    guard let points = stroke?.points else { return }
    let tail = points.suffix(4)
    guard let first = tail.first else { return }
    var box = CGRect(x: first.x, y: first.y, width: 0, height: 0)
    for point in tail {
      box = box.union(CGRect(x: point.x, y: point.y, width: 0, height: 0))
    }
    let reach = (stroke?.pen.width ?? 0) + 2
    setNeedsDisplay(box.insetBy(dx: -reach, dy: -reach))
  }

  /// Whether the event comes from a tablet pen rather than a mouse or a trackpad.
  private func isTabletEvent(_ event: NSEvent) -> Bool {
    switch event.type {
    case .tabletPoint:
      return true
    case .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .rightMouseDragged,
      .rightMouseUp, .otherMouseDown, .otherMouseDragged, .otherMouseUp:
      return event.subtype == .tabletPoint
    default:
      return false
    }
  }
}

// MARK: Text editing

extension StrokeInputView {
  /// A new, empty box at a click, in the current style, kept inside the page.
  private func newTextBox(at location: CGPoint) -> TextBox {
    var box = textStyle
    box = TextBox(
      text: "", x: location.x, y: location.y,
      width: min(TextBox.defaultWidth, max(40, Double(pageSize.width - location.x) - 4)),
      fontName: box.fontName, size: box.size, isBold: box.isBold, alignment: box.alignment,
      color: box.color, isItalic: box.isItalic)
    return box
  }

  /// Puts a text view over the box and gives it the keyboard, so typing edits in place.
  private func beginTextEditing(_ box: TextBox) {
    let view = TextEditorView(box: box)
    view.onChange = { [weak self] text in
      guard let self, var box = self.editing?.box else { return }
      box.text = text
      self.editing?.box = box
      self.editing?.view.fit(box)
      self.onTextPreview(box)
    }
    view.onEscape = { [weak self] in self?.endTextEditing() }
    view.onStyleKey = { [weak self] change in
      guard let self, var box = self.editing?.box else { return }
      change(&box)
      self.editing?.box = box
      self.editing?.view.restyle(box)
      self.onTextPreview(box)
      self.onTextEditStart(box)
      self.needsDisplay = true
    }
    // The resignation is reported later in the run loop, by when another box may be open: it
    // ends only its own edit.
    view.onResign = { [weak self, weak view] in
      if let view, self?.editing?.view === view { self?.endTextEditing() }
    }
    addSubview(view)
    editing = (box, view)
    onTextEditStart(box)
    window?.makeFirstResponder(view)
    needsDisplay = true
  }

  /// Ends the edit in progress, handing the box to the owner.
  func endTextEditing() {
    guard let (box, view) = editing else { return }
    editing = nil
    view.removeFromSuperview()
    window?.makeFirstResponder(self)
    let original = editingOriginal
    editingOriginal = nil
    onTextCommit(box, original)
    needsDisplay = true
  }
}

/// The text view that edits a text box in place, laid out like the box is drawn so the text
/// does not move when the edit ends.
final class TextEditorView: NSTextView {
  /// Called with the whole text after each change.
  var onChange: (String) -> Void = { _ in }
  /// Called when Escape is pressed.
  var onEscape: () -> Void = {}
  /// Called after the view lost the keyboard focus.
  var onResign: () -> Void = {}

  /// The text system behind the view. The text view does not own it, so the editor keeps it.
  private let storage = NSTextStorage()

  init(box: TextBox) {
    let layout = NSLayoutManager()
    storage.addLayoutManager(layout)
    let container = NSTextContainer(
      size: NSSize(width: box.width, height: .greatestFiniteMagnitude))
    layout.addTextContainer(container)
    super.init(frame: box.bounds, textContainer: container)
    drawsBackground = false
    isRichText = false
    allowsUndo = true
    isVerticallyResizable = false
    isHorizontallyResizable = false
    textContainerInset = .zero
    textContainer?.lineFragmentPadding = 0
    textContainer?.widthTracksTextView = true
    wantsLayer = true
    layer?.borderWidth = 0.5
    layer?.borderColor = NSColor.controlAccentColor.cgColor
    string = box.text
    restyle(box)
  }

  override init(frame: NSRect, textContainer: NSTextContainer?) {
    super.init(frame: frame, textContainer: textContainer)
  }

  required init?(coder: NSCoder) { nil }

  /// Applies the box's font, color and alignment to the whole text and to what is typed next.
  func restyle(_ box: TextBox) {
    let c = box.color.count == 4 ? box.color : [0, 0, 0, 1]
    let color = NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: c[3])
    let font = TextRenderer.font(of: box) as NSFont
    let alignment: NSTextAlignment =
      switch box.alignment {
      case .left: .left
      case .center: .center
      case .right: .right
      case .justified: .justified
      }
    self.font = font
    textColor = color
    self.alignment = alignment
    insertionPointColor = color
    typingAttributes[.font] = font
    typingAttributes[.foregroundColor] = color
    fit(box)
  }

  /// Resizes the view to the height the box's text needs.
  func fit(_ box: TextBox) {
    var sized = box
    sized.text = string
    setFrameSize(NSSize(width: box.width, height: sized.bounds.height))
  }

  override func didChangeText() {
    super.didChangeText()
    onChange(string)
  }

  /// The editor keeps its typing steps to itself: the page records the edit as one step, and
  /// the document's undo stack must not fill with steps of a view that is gone.
  private let ownUndoManager = UndoManager()
  override var undoManager: UndoManager? { ownUndoManager }

  override func cancelOperation(_ sender: Any?) { onEscape() }

  /// Called with a style change asked from the keyboard: ⌘B, ⌘I, ⌘+ and ⌘-.
  var onStyleKey: ((inout TextBox) -> Void) -> Void = { _ in }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard
      event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
        || event.modifierFlags.intersection(.deviceIndependentFlagsMask) == [.command, .shift]
    else { return super.performKeyEquivalent(with: event) }
    switch event.charactersIgnoringModifiers {
    case "b": onStyleKey { $0.isBold.toggle() }
    case "i": onStyleKey { $0.isItalic.toggle() }
    case "+", "=": onStyleKey { $0.size = min($0.size + 1, 200) }
    case "-": onStyleKey { $0.size = max($0.size - 1, 6) }
    default: return super.performKeyEquivalent(with: event)
    }
    return true
  }

  /// Clicking another page or control ends the edit too, so no text stays unsaved.
  override func resignFirstResponder() -> Bool {
    let resigned = super.resignFirstResponder()
    if resigned { DispatchQueue.main.async { [onResign] in onResign() } }
    return resigned
  }
}
