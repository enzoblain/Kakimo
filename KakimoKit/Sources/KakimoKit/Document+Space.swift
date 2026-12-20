import Foundation

/// The vertical space tool.
extension Document {
  /// Inserts blank space at a height of a page, pushing everything below it down.
  ///
  /// The pages are treated as one continuous column: strokes on the page at or below `y`, and
  /// every stroke of the following pages, move down by `amount`. A stroke pushed past the bottom
  /// of its page moves to the top of the next one, which is added if the document ends there.
  /// A stroke counts as below `y` when its top is. The whole insertion is one undo step and
  /// clears the selection of the pages it touches.
  ///
  /// - Parameters:
  ///   - y: Where the space opens, in points from the top of the page.
  ///   - amount: The height of the space, in points, above 0.
  ///   - pageIndex: The page the tool was used on.
  /// - Returns: Whether anything was inserted.
  @discardableResult
  public func insertSpace(at y: Double, amount: Double, onPage pageIndex: Int) -> Bool {
    guard pages.indices.contains(pageIndex), amount > 0, amount.isFinite, y.isFinite else {
      return false
    }
    undoManager?.beginUndoGrouping()
    defer { undoManager?.endUndoGrouping() }

    let shift = StrokeTransform(translateX: 0, translateY: amount)
    // Pushed ink goes to the layer at the same position on the next page: layer identities
    // are per page, so matching by id would pile a duplicate layer on every page it reaches.
    var carry: [Layer] = []
    var index = pageIndex
    while index < pages.count || carry.contains(where: { !$0.strokes.isEmpty }) {
      if index == pages.count { addPage() }
      let page = pages[index]
      let isFirst = index == pageIndex
      let height = page.size.height
      let wrap = StrokeTransform(translateX: 0, translateY: -height)

      var layers = page.layers
      for extra in carry.dropFirst(layers.count) {
        layers.append(Layer(name: extra.name, isVisible: extra.isVisible))
      }
      var next: [Layer] = []
      var changed = carry.contains { !$0.strokes.isEmpty }
      for position in layers.indices {
        let incoming = position < carry.count ? carry[position].strokes : []
        let own = layers[position].strokes.map { stroke -> Stroke in
          guard let top = stroke.bounds?.minY, isFirst ? top >= y : true else { return stroke }
          changed = true
          return stroke.transformed(by: shift)
        }
        var kept: [Stroke] = []
        var overflow: [Stroke] = []
        for stroke in own + incoming {
          if let top = stroke.bounds?.minY, top >= height {
            overflow.append(stroke.transformed(by: wrap))
          } else {
            kept.append(stroke)
          }
        }
        layers[position].strokes = kept
        next.append(
          Layer(
            name: layers[position].name, isVisible: layers[position].isVisible,
            strokes: overflow))
      }
      if changed {
        page.clearSelection()
        page.replace(with: layers, actionName: "Insert Space")
      }
      carry = next
      index += 1
    }
    undoManager?.setActionName(localized("Insert Space"))
    return true
  }
}
