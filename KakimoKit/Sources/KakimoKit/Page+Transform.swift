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

  /// Scales the selected strokes around the opposite corner or any anchor. Pen widths are kept;
  /// use ``setSelectionWidth(_:)`` to change them.
  ///
  /// - Parameters:
  ///   - scaleX: Horizontal factor, above 0.
  ///   - scaleY: Vertical factor, above 0.
  ///   - anchorX: Horizontal coordinate of the fixed point.
  ///   - anchorY: Vertical coordinate of the fixed point.
  /// - Returns: Whether the selection was resized.
  @discardableResult
  public func resizeSelection(
    scaleX: Double, scaleY: Double, anchorX: Double, anchorY: Double
  ) -> Bool {
    guard scaleX > 0, scaleY > 0, scaleX.isFinite, scaleY.isFinite else { return false }
    return transformSelection(
      StrokeTransform(anchorX: anchorX, anchorY: anchorY, scaleX: scaleX, scaleY: scaleY),
      name: "Resize")
  }

  /// Rotates the selected strokes around the center of their bounds.
  ///
  /// - Parameter angle: The rotation in radians, clockwise on screen.
  /// - Returns: Whether the selection was rotated.
  @discardableResult
  public func rotateSelection(by angle: Double) -> Bool {
    guard angle != 0, let box = HitTesting.bounds(of: selection, in: layers) else { return false }
    return transformSelection(
      StrokeTransform(
        anchorX: (box.minX + box.maxX) / 2, anchorY: (box.minY + box.maxY) / 2, rotation: angle),
      name: "Rotate")
  }

  /// Gives the selected strokes a color, keeping each stroke's own opacity.
  ///
  /// - Parameter color: Red, green and blue components from 0 to 1; a fourth is ignored.
  /// - Returns: Whether a stroke changed.
  @discardableResult
  public func recolorSelection(_ color: [Double]) -> Bool {
    guard color.count >= 3 else { return false }
    return editSelection(name: "Change Color") { stroke in
      let alpha = stroke.pen.color.count > 3 ? stroke.pen.color[3] : 1
      stroke.pen.color = [color[0], color[1], color[2], alpha]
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

  /// Copies the selected strokes.
  ///
  /// - Returns: The clipboard, or `nil` if nothing is selected.
  public func copySelection() -> StrokeClipboard? {
    let copied = selectedStrokes
    return copied.isEmpty ? nil : StrokeClipboard(strokes: copied)
  }

  /// Puts a clipboard on top of the active layer and selects the pasted strokes.
  ///
  /// - Parameters:
  ///   - clipboard: The strokes to paste.
  ///   - dx: Horizontal offset from the original position, in points.
  ///   - dy: Vertical offset from the original position, in points.
  public func paste(_ clipboard: StrokeClipboard, dx: Double = 0, dy: Double = 0) {
    guard !clipboard.strokes.isEmpty else { return }
    let shift = StrokeTransform(translateX: dx, translateY: dy)
    var new = layers
    let index = layers.firstIndex { $0.id == activeLayerID } ?? layers.count - 1
    let start = new[index].strokes.count
    new[index].strokes += clipboard.strokes.map { $0.transformed(by: shift) }
    new[index].isVisible = true
    let id = new[index].id
    let count = clipboard.strokes.count
    replace(with: new, actionName: "Paste")
    selection = Set((start..<start + count).map { StrokeReference(layerID: id, index: $0) })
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
      var items = layer.strokes.enumerated().map {
        (stroke: $1, selected: selection.contains(StrokeReference(layerID: layer.id, index: $0)))
      }
      guard items.contains(where: \.selected) else { continue }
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
      new[layerIndex].strokes = items.map(\.stroke)
      for (i, item) in items.enumerated() where item.selected {
        newSelection.insert(StrokeReference(layerID: layer.id, index: i))
      }
    }
    guard new != layers else { return false }
    replace(with: new, actionName: "Arrange")
    selection = newSelection
    return true
  }

  private func transformSelection(_ transform: StrokeTransform, name: String) -> Bool {
    editSelection(name: name) { $0 = $0.transformed(by: transform) }
  }

  /// Applies an edit to every selected stroke as one undo step, then restores the selection,
  /// which any layer change clears.
  private func editSelection(name: String, _ edit: (inout Stroke) -> Void) -> Bool {
    let kept = selection
    var new = layers
    for reference in kept {
      guard let l = new.firstIndex(where: { $0.id == reference.layerID }),
        new[l].strokes.indices.contains(reference.index)
      else { continue }
      edit(&new[l].strokes[reference.index])
    }
    guard new != layers else { return false }
    replace(with: new, actionName: name)
    selection = kept
    return true
  }
}
