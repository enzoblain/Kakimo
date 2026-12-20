import CoreGraphics
import Foundation

/// Operations on the selection. Each is one undo step and keeps the strokes selected, so a
/// drag handle can be used again right after.
extension Page {
  /// Moves the selected strokes.
  ///
  /// - Parameters:
  ///   - dx: Horizontal distance, in points.
  ///   - dy: Vertical distance, in points.
  /// - Returns: Whether anything was selected.
  @discardableResult
  public func moveSelection(dx: Double, dy: Double) -> Bool {
    guard dx != 0 || dy != 0 else { return false }
    return transformSelection(StrokeTransform(translateX: dx, translateY: dy), name: "Move")
  }

  /// Scales the selected strokes around the opposite corner or any anchor. Pen widths are kept
  /// unless `preservesLineWidth` is `false`; use ``setSelectionWidth(_:)`` to change them.
  ///
  /// - Parameters:
  ///   - scaleX: Horizontal factor, above 0.
  ///   - scaleY: Vertical factor, above 0.
  ///   - anchorX: Horizontal coordinate of the fixed point.
  ///   - anchorY: Vertical coordinate of the fixed point.
  ///   - preservesLineWidth: Whether pen widths stay as they are; when `false` they scale with
  ///     the selection.
  /// - Returns: Whether the selection was resized.
  @discardableResult
  public func resizeSelection(
    scaleX: Double, scaleY: Double, anchorX: Double, anchorY: Double,
    preservesLineWidth: Bool = true
  ) -> Bool {
    guard scaleX > 0, scaleY > 0, scaleX.isFinite, scaleY.isFinite else { return false }
    return transformSelection(
      StrokeTransform(anchorX: anchorX, anchorY: anchorY, scaleX: scaleX, scaleY: scaleY),
      name: "Resize", scalingWidth: !preservesLineWidth)
  }

  /// Rotates the selected strokes around the center of their bounds.
  ///
  /// - Parameter angle: The rotation in radians, clockwise on screen.
  /// - Returns: Whether the selection was rotated.
  @discardableResult
  public func rotateSelection(by angle: Double) -> Bool {
    guard angle != 0, let box = selectionBounds else { return false }
    return transformSelection(
      StrokeTransform(
        anchorX: (box.minX + box.maxX) / 2, anchorY: (box.minY + box.maxY) / 2, rotation: angle),
      name: "Rotate")
  }

  /// Gives the selected strokes and text boxes a color, keeping each one's own opacity.
  /// Formulas keep theirs: their color is part of their rendering.
  ///
  /// - Parameter color: Red, green and blue components from 0 to 1; a fourth is ignored.
  /// - Returns: Whether anything changed.
  @discardableResult
  public func recolorSelection(_ color: [Double]) -> Bool {
    guard color.count >= 3 else { return false }
    func recolored(_ old: [Double]) -> [Double] {
      [color[0], color[1], color[2], old.count > 3 ? old[3] : 1]
    }
    return editSelection(name: "Change Color") { stroke in
      stroke.pen.color = recolored(stroke.pen.color)
    } objects: { contents in
      for index in contents.textBoxes.indices
      where selectedObjects.contains(.textBox(contents.textBoxes[index].id)) {
        contents.textBoxes[index].color = recolored(contents.textBoxes[index].color)
      }
    }
  }

  /// Sets the pen width of the selected strokes.
  ///
  /// - Parameter width: The width in points, above 0.
  /// - Returns: Whether a stroke changed.
  @discardableResult
  public func setSelectionWidth(_ width: Double) -> Bool {
    guard width > 0, width.isFinite else { return false }
    return editSelection(name: "Change Stroke Width") { $0.pen.width = width }
  }

  /// Gives the selected strokes a line style, as one undo step.
  ///
  /// - Parameter dash: The new line style.
  /// - Returns: Whether a stroke changed.
  @discardableResult
  public func setSelectionDash(_ dash: Pen.Dash) -> Bool {
    editSelection(name: "Change Line Style") { $0.pen.dash = dash }
  }

  /// Gives the selected strokes a fill opacity, as one undo step.
  ///
  /// - Parameter fill: The opacity of the fill, from 0 (no fill) to 1.
  /// - Returns: Whether a stroke changed.
  @discardableResult
  public func setSelectionFill(_ fill: Double) -> Bool {
    guard fill.isFinite else { return false }
    return editSelection(name: "Change Fill") { $0.pen.fill = min(max(fill, 0), 1) }
  }

  /// Copies the selected strokes and objects.
  ///
  /// - Returns: The clipboard, or `nil` if nothing is selected. It names the attachments of
  ///   the pictures and formulas it holds; ``Document/clipboard(of:)`` adds their bytes.
  public func copySelection() -> StrokeClipboard? {
    guard hasSelection else { return nil }
    return StrokeClipboard(
      strokes: selectedStrokes,
      textBoxes: textBoxes.filter { selectedObjects.contains(.textBox($0.id)) },
      images: images.filter { selectedObjects.contains(.image($0.id)) },
      formulas: formulas.filter { selectedObjects.contains(.formula($0.id)) })
  }

  /// Removes the selected strokes and objects, as one undo step.
  ///
  /// - Returns: Whether anything was selected.
  @discardableResult
  public func deleteSelection() -> Bool {
    removeSelection(actionName: "Delete")
  }

  /// Copies the selection, then removes it as one undo step.
  ///
  /// - Returns: The clipboard, or `nil` if nothing is selected.
  public func cutSelection() -> StrokeClipboard? {
    guard let clipboard = copySelection() else { return nil }
    removeSelection(actionName: "Cut")
    return clipboard
  }

  /// Removes what is selected and records it under a name.
  @discardableResult
  private func removeSelection(actionName: String) -> Bool {
    guard hasSelection else { return false }
    var new = contents
    for (l, layer) in new.layers.enumerated() {
      new.layers[l].strokes = layer.strokes.enumerated()
        .filter { !selection.contains(StrokeReference(layerID: layer.id, index: $0.offset)) }
        .map(\.element)
    }
    new.textBoxes.removeAll { selectedObjects.contains(.textBox($0.id)) }
    new.images.removeAll { selectedObjects.contains(.image($0.id)) }
    new.formulas.removeAll { selectedObjects.contains(.formula($0.id)) }
    replaceContents(with: new, actionName: actionName)
    return true
  }

  /// Puts a clipboard on the page and selects what was pasted, as one undo step: strokes on
  /// top of the active layer, objects on top of their kind, each object with a new identity.
  ///
  /// - Parameters:
  ///   - clipboard: The strokes and objects to paste.
  ///   - dx: Horizontal offset from the original position, in points.
  ///   - dy: Vertical offset from the original position, in points.
  public func paste(_ clipboard: StrokeClipboard, dx: Double = 0, dy: Double = 0) {
    guard !clipboard.isEmpty else { return }
    let shift = StrokeTransform(translateX: dx, translateY: dy)
    var new = contents
    let index = layers.firstIndex { $0.id == activeLayerID } ?? layers.count - 1
    let start = new.layers[index].strokes.count
    new.layers[index].strokes += clipboard.strokes.map { $0.transformed(by: shift) }
    if !clipboard.strokes.isEmpty { new.layers[index].isVisible = true }
    let id = new.layers[index].id
    var objects: Set<PageObject> = []
    for box in clipboard.textBoxes {
      var copy = box.withNewIdentity()
      copy.x += dx
      copy.y += dy
      new.textBoxes.append(copy)
      objects.insert(.textBox(copy.id))
    }
    for image in clipboard.images {
      var copy = PageImage(
        attachment: image.attachment, rect: image.rect.offsetBy(dx: dx, dy: dy), link: image.link,
        angle: image.angle)
      copy.rect = copy.rect.standardized
      new.images.append(copy)
      objects.insert(.image(copy.id))
    }
    for formula in clipboard.formulas {
      new.formulas.append(
        PageFormula(
          source: formula.source, packages: formula.packages,
          rect: formula.rect.offsetBy(dx: dx, dy: dy), color: formula.color,
          fontSize: formula.fontSize, attachment: formula.attachment, angle: formula.angle))
      objects.insert(.formula(new.formulas[new.formulas.count - 1].id))
    }
    replaceContents(with: new, actionName: "Paste")
    selection = Set(
      (start..<start + clipboard.strokes.count).map { StrokeReference(layerID: id, index: $0) })
    selectedObjects = objects
  }

  /// Where a paste of a clipboard should go: in place, unless the page still shows the very
  /// same content there (a copy pasted back on its own page), in which case it steps down and
  /// to the right until it lands on free space, so the copy does not hide the original. The
  /// result is then nudged so the content stays on the page when it fits, which near an edge
  /// can bring it back over the original.
  ///
  /// - Parameters:
  ///   - clipboard: The content about to be pasted.
  ///   - step: The distance of each step on both axes, in points.
  /// - Returns: The offset to pass to ``paste(_:dx:dy:)``.
  public func pasteOffset(for clipboard: StrokeClipboard, step: Double = 12) -> (
    dx: Double, dy: Double
  ) {
    var offset = 0.0
    let existing = Set(layers.flatMap(\.strokes))
    // A bounded search: after this many steps the copy is far enough to be seen anyway.
    for _ in 0..<50 {
      guard overlapsExistingContent(clipboard, offset: offset, strokes: existing) else { break }
      offset += step
    }
    var dx = offset
    var dy = offset
    if let box = clipboard.bounds {
      let width = Double(size.width)
      let height = Double(size.height)
      if box.width <= width {
        dx = min(max(dx, -box.minX), width - box.maxX)
      }
      if box.height <= height {
        dy = min(max(dy, -box.minY), height - box.maxY)
      }
    }
    return (dx, dy)
  }

  /// Whether pasting a clipboard at an offset would put something exactly on top of the same
  /// thing already on the page.
  private func overlapsExistingContent(
    _ clipboard: StrokeClipboard, offset: Double, strokes existing: Set<Stroke>
  ) -> Bool {
    let shift = StrokeTransform(translateX: offset, translateY: offset)
    if clipboard.strokes.contains(where: { existing.contains($0.transformed(by: shift)) }) {
      return true
    }
    if clipboard.textBoxes.contains(where: { box in
      textBoxes.contains {
        $0.text == box.text && $0.x == box.x + offset && $0.y == box.y + offset
      }
    }) {
      return true
    }
    let rects =
      images.map(\.rect) + formulas.map(\.rect)
    return (clipboard.images.map(\.rect) + clipboard.formulas.map(\.rect)).contains { rect in
      rects.contains { $0 == rect.offsetBy(dx: offset, dy: offset) }
    }
  }

  /// Copies the selection and pastes it offset, as one undo step.
  ///
  /// - Parameter offset: Distance from the original on both axes, in points.
  /// - Returns: Whether anything was selected.
  @discardableResult
  public func duplicateSelection(offset: Double = 12) -> Bool {
    guard let clipboard = copySelection() else { return false }
    paste(clipboard, dx: offset, dy: offset)
    return true
  }

  /// Changes where the selected strokes sit in the drawing order of their layer.
  ///
  /// - Parameter move: The direction to move.
  /// - Returns: Whether the order changed.
  @discardableResult
  public func reorderSelection(_ move: ZOrderMove) -> Bool {
    var new = layers
    var newSelection: Set<StrokeReference> = []
    for (layerIndex, layer) in layers.enumerated() {
      let ordered = Self.reordered(
        layer.strokes.enumerated().map { $0 }, move: move,
        isSelected: { selection.contains(StrokeReference(layerID: layer.id, index: $0.offset)) })
      guard ordered.moved.contains(where: { $0 }) else { continue }
      new[layerIndex].strokes = ordered.items.map(\.element)
      for (i, isSelected) in ordered.moved.enumerated() where isSelected {
        newSelection.insert(StrokeReference(layerID: layer.id, index: i))
      }
    }
    // Pictures, formulas and text boxes keep their own drawing order, within their kind.
    var changed = contents
    changed.layers = new
    changed.images =
      Self.reordered(
        images, move: move, isSelected: { selectedObjects.contains(.image($0.id)) }
      ).items
    changed.formulas =
      Self.reordered(
        formulas, move: move, isSelected: { selectedObjects.contains(.formula($0.id)) }
      ).items
    changed.textBoxes =
      Self.reordered(
        textBoxes, move: move, isSelected: { selectedObjects.contains(.textBox($0.id)) }
      ).items
    guard changed != contents else { return false }
    let kept = selectedObjects
    replaceContents(with: changed, actionName: "Arrange")
    selection = newSelection
    selectedObjects = kept
    return true
  }

  /// Moves the selected items of a list in the drawing order.
  ///
  /// - Returns: The new list, and for each of its positions whether it holds a selected item.
  private static func reordered<T>(
    _ list: [T], move: ZOrderMove, isSelected: (T) -> Bool
  ) -> (items: [T], moved: [Bool]) {
    var items = list.map { (item: $0, selected: isSelected($0)) }
    switch move {
    case .toFront:
      items = items.filter { !$0.selected } + items.filter(\.selected)
    case .toBack:
      items = items.filter(\.selected) + items.filter { !$0.selected }
    case .forward:
      for i in stride(from: items.count - 2, through: 0, by: -1)
      where items[i].selected && !items[i + 1].selected {
        items.swapAt(i, i + 1)
      }
    case .backward:
      for i in 1..<max(items.count, 1) where items[i].selected && !items[i - 1].selected {
        items.swapAt(i, i - 1)
      }
    }
    return (items.map(\.item), items.map(\.selected))
  }

  /// Moves each selected stroke to the nearest visible layer above or below its own, on top of
  /// that layer's strokes, as Xournal++'s Move Selection Layer Up and Down do. Strokes with no
  /// such layer stay where they are. One undo step; the strokes stay selected.
  ///
  /// - Parameter up: Whether to move to the layer above, otherwise below.
  /// - Returns: Whether any stroke moved.
  @discardableResult
  public func moveSelectionToLayer(up: Bool) -> Bool {
    var new = layers
    var moved: [(target: Int, stroke: Stroke)] = []
    var removed: [Int: Set<Int>] = [:]
    for (layerIndex, layer) in layers.enumerated() {
      let steps =
        up
        ? Array(layers.indices.suffix(from: layerIndex + 1))
        : Array(layers.indices.prefix(upTo: layerIndex).reversed())
      guard let target = steps.first(where: { layers[$0].isVisible }) else { continue }
      for index in layer.strokes.indices
      where selection.contains(StrokeReference(layerID: layer.id, index: index)) {
        moved.append((target, layer.strokes[index]))
        removed[layerIndex, default: []].insert(index)
      }
    }
    guard !moved.isEmpty else { return false }
    for (layerIndex, indices) in removed {
      new[layerIndex].strokes = new[layerIndex].strokes.enumerated()
        .filter { !indices.contains($0.offset) }.map(\.element)
    }
    var newSelection = selection.filter { reference in
      !removed.contains { layers[$0.key].id == reference.layerID }
    }
    for entry in moved {
      new[entry.target].strokes.append(entry.stroke)
      newSelection.insert(
        StrokeReference(layerID: new[entry.target].id, index: new[entry.target].strokes.count - 1))
    }
    replace(with: new, actionName: "Move to Layer")
    selection = newSelection
    return true
  }

  private func transformSelection(
    _ transform: StrokeTransform, name: String, scalingWidth: Bool = false
  ) -> Bool {
    editSelection(name: name) {
      $0 = $0.transformed(by: transform, scalingWidth: scalingWidth)
    } objects: { contents in
      for index in contents.textBoxes.indices
      where selectedObjects.contains(.textBox(contents.textBoxes[index].id)) {
        contents.textBoxes[index] = contents.textBoxes[index].transformed(by: transform)
      }
      for index in contents.images.indices
      where selectedObjects.contains(.image(contents.images[index].id)) {
        contents.images[index].rect = contents.images[index].rect.transformed(by: transform)
        contents.images[index].angle += transform.rotation
      }
      for index in contents.formulas.indices
      where selectedObjects.contains(.formula(contents.formulas[index].id)) {
        var formula = contents.formulas[index]
        formula.rect = formula.rect.transformed(by: transform)
        formula.angle += transform.rotation
        formula.fontSize = max(formula.fontSize * abs(transform.scaleY), 1)
        contents.formulas[index] = formula
      }
    }
  }

  /// Restyles the selected text boxes (font, size, weight, alignment), as one undo step.
  ///
  /// - Parameters:
  ///   - name: The undo step's name.
  ///   - edit: Changes one box's style.
  /// - Returns: Whether anything changed.
  @discardableResult
  public func restyleSelectedText(
    named name: String = "Change Font", _ edit: (inout TextBox) -> Void
  ) -> Bool {
    editSelection(name: name) { _ in
    } objects: { contents in
      for index in contents.textBoxes.indices
      where selectedObjects.contains(.textBox(contents.textBoxes[index].id)) {
        edit(&contents.textBoxes[index])
      }
    }
  }

  /// Applies an edit to every selected stroke, and another to the objects, as one undo step,
  /// then restores the stroke selection, which any layer change clears.
  private func editSelection(
    name: String, _ edit: (inout Stroke) -> Void,
    objects: (inout Contents) -> Void = { _ in }
  ) -> Bool {
    let kept = selection
    var new = contents
    for reference in kept {
      guard let l = new.layers.firstIndex(where: { $0.id == reference.layerID }),
        new.layers[l].strokes.indices.contains(reference.index)
      else { continue }
      edit(&new.layers[l].strokes[reference.index])
    }
    objects(&new)
    guard new != contents else { return false }
    replaceContents(with: new, actionName: name)
    selection = kept
    return true
  }

  // MARK: Bounds

  /// The frame of every object on the page, text boxes first, then pictures and formulas.
  public var objectFrames: [(object: PageObject, frame: CGRect)] {
    textBoxes.map { (.textBox($0.id), $0.frame) } + images.map { (.image($0.id), $0.frame) }
      + formulas.map { (.formula($0.id), $0.frame) }
  }

  /// The smallest rectangle holding the selected strokes (with half their width) and objects.
  public var selectionBounds: StrokeBounds? {
    var result = HitTesting.bounds(of: selection, in: layers)
    for entry in objectFrames where selectedObjects.contains(entry.object) {
      let f = entry.frame.standardized
      let box = StrokeBounds(minX: f.minX, minY: f.minY, maxX: f.maxX, maxY: f.maxY)
      result = result.map { $0.union(box) } ?? box
    }
    return result
  }

  /// The element a click with a selection tool picks; see
  /// ``HitTesting/hit(atX:y:tolerance:layers:textBoxes:images:formulas:)``.
  public func hit(atX x: Double, y: Double, tolerance: Double) -> PageHit? {
    HitTesting.hit(
      atX: x, y: y, tolerance: tolerance, layers: layers,
      textBoxes: textBoxes.map { ($0.id, $0.frame) }, images: images.map { ($0.id, $0.frame) },
      formulas: formulas.map { ($0.id, $0.frame) })
  }
}

extension StrokeBounds {
  /// The smallest rectangle holding both.
  public func union(_ other: StrokeBounds) -> StrokeBounds {
    StrokeBounds(
      minX: min(minX, other.minX), minY: min(minY, other.minY), maxX: max(maxX, other.maxX),
      maxY: max(maxY, other.maxY))
  }
}

extension CGRect {
  /// The rectangle an object framed by this one occupies after a transform: its center
  /// follows the transform and its size the scale; the objects add the rotation to their own
  /// ``PageImage/angle``, so the rectangle itself stays unrotated.
  public func transformed(by transform: StrokeTransform) -> CGRect {
    let center = transform.apply(x: Double(midX), y: Double(midY))
    let w = Double(width) * abs(transform.scaleX)
    let h = Double(height) * abs(transform.scaleY)
    return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
  }
}

extension TextBox {
  /// The box after a transform: its center follows it, its width and font size follow the
  /// scale, and the text stays upright.
  func transformed(by transform: StrokeTransform) -> TextBox {
    let center = transform.apply(x: Double(bounds.midX), y: Double(bounds.midY))
    var copy = self
    copy.angle += transform.rotation
    copy.width = max(width * abs(transform.scaleX), 10)
    copy.size = max(size * abs(transform.scaleY), 1)
    let height = Double(copy.bounds.height)
    copy.x = center.x - copy.width / 2
    copy.y = center.y - height / 2
    return copy
  }

  /// A copy of the box with a new identity, for pasting.
  func withNewIdentity() -> TextBox {
    TextBox(
      text: text, x: x, y: y, width: width, fontName: fontName, size: size, isBold: isBold,
      alignment: alignment, color: color, link: link, isItalic: isItalic, angle: angle)
  }
}
