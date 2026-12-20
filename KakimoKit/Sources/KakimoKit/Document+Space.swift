import CoreGraphics
import Foundation

/// What the vertical space tool moves on a page, and where.
///
/// The tool moves the ink of the active layer and every text box, picture and formula on one
/// side of the press: below it, or above it when reversed. Both the live preview and the edit
/// use these rules, so the release leaves things where the preview showed them.
public enum VerticalSpace {
  /// Whether an element spanning `top`…`bottom` is on the moving side of the press.
  ///
  /// - Parameters:
  ///   - top: The element's top, in page points.
  ///   - bottom: The element's bottom, in page points.
  ///   - y: The height of the press.
  ///   - above: Whether what is above the press moves instead of what is below.
  /// - Returns: `true` when the element's top is at or below `y` (its bottom at or above `y`
  ///   when reversed): an element across the press stays put.
  public static func moves(top: Double, bottom: Double, at y: Double, above: Bool) -> Bool {
    above ? bottom <= y : top >= y
  }

  /// The strokes with those on the moving side shifted vertically.
  ///
  /// - Parameters:
  ///   - strokes: The strokes of the active layer.
  ///   - y: The height of the press.
  ///   - dy: How far they move, positive downwards.
  ///   - above: Whether what is above the press moves.
  /// - Returns: The strokes in the same order.
  public static func shifted(_ strokes: [Stroke], at y: Double, by dy: Double, above: Bool)
    -> [Stroke]
  {
    let shift = StrokeTransform(translateX: 0, translateY: dy)
    return strokes.map { stroke in
      guard let box = stroke.bounds,
        moves(top: box.minY, bottom: box.maxY, at: y, above: above)
      else { return stroke }
      return stroke.transformed(by: shift)
    }
  }

  /// The text boxes with those on the moving side shifted vertically.
  ///
  /// - Parameters:
  ///   - boxes: The page's text boxes.
  ///   - y: The height of the press.
  ///   - dy: How far they move, positive downwards.
  ///   - above: Whether what is above the press moves.
  /// - Returns: The boxes in the same order.
  public static func shifted(_ boxes: [TextBox], at y: Double, by dy: Double, above: Bool)
    -> [TextBox]
  {
    boxes.map { box in
      guard moves(rect: box.bounds, at: y, above: above) else { return box }
      var moved = box
      moved.y += dy
      return moved
    }
  }

  /// The pictures with those on the moving side shifted vertically.
  ///
  /// - Parameters:
  ///   - images: The page's pictures.
  ///   - y: The height of the press.
  ///   - dy: How far they move, positive downwards.
  ///   - above: Whether what is above the press moves.
  /// - Returns: The pictures in the same order.
  public static func shifted(_ images: [PageImage], at y: Double, by dy: Double, above: Bool)
    -> [PageImage]
  {
    images.map { image in
      guard moves(rect: image.rect, at: y, above: above) else { return image }
      var moved = image
      moved.rect = image.rect.offsetBy(dx: 0, dy: dy)
      return moved
    }
  }

  /// The formulas with those on the moving side shifted vertically.
  ///
  /// - Parameters:
  ///   - formulas: The page's formulas.
  ///   - y: The height of the press.
  ///   - dy: How far they move, positive downwards.
  ///   - above: Whether what is above the press moves.
  /// - Returns: The formulas in the same order.
  public static func shifted(
    _ formulas: [PageFormula], at y: Double, by dy: Double, above: Bool
  ) -> [PageFormula] {
    formulas.map { formula in
      guard moves(rect: formula.rect, at: y, above: above) else { return formula }
      var moved = formula
      moved.rect = formula.rect.offsetBy(dx: 0, dy: dy)
      return moved
    }
  }

  private static func moves(rect: CGRect, at y: Double, above: Bool) -> Bool {
    moves(top: rect.minY, bottom: rect.maxY, at: y, above: above)
  }
}

/// The vertical space tool.
extension Document {
  /// Opens or closes space at a height of a page by moving what is on one side of it.
  ///
  /// The ink of the page's active layer and the page's text boxes, pictures and formulas move
  /// by `amount` when they lie below `y` (above it when `above` is set); an element across `y`
  /// stays. Opening space downwards treats the pages as one continuous column: the same layer
  /// and the objects of every following page move down too, and what is pushed past the
  /// bottom of a page moves to the top of the next one, which is added if the document ends
  /// there. In the other cases only this page changes and elements may leave it, as in
  /// Xournal++. The whole edit is one undo step and clears the selection of the pages it
  /// touches.
  ///
  /// - Parameters:
  ///   - y: The height of the press, in points from the top of the page.
  ///   - amount: How far the moving side goes, in points, positive downwards: below the press
  ///     a positive amount opens space and a negative one closes it; above it, the reverse.
  ///   - pageIndex: The page the tool was used on.
  ///   - above: Whether what is above the press moves instead of what is below.
  /// - Returns: Whether anything was changed.
  @discardableResult
  public func insertSpace(
    at y: Double, amount: Double, onPage pageIndex: Int, above: Bool = false
  ) -> Bool {
    guard pages.indices.contains(pageIndex), amount != 0, amount.isFinite, y.isFinite else {
      return false
    }
    let source = pages[pageIndex]
    guard let layer = source.layers.firstIndex(where: { $0.id == source.activeLayerID }) else {
      return false
    }
    undoManager?.beginUndoGrouping()
    defer { undoManager?.endUndoGrouping() }

    let flows = amount > 0 && !above
    // Pushed ink goes to the layer at the same position on the next page: layer identities
    // are per page, so matching by id would pile a duplicate layer on every page it reaches.
    var carry = Page.Contents(layers: [], textBoxes: [], images: [], formulas: [])
    var index = pageIndex
    repeat {
      if index == pages.count { addPage() }
      let page = pages[index]
      let isFirst = index == pageIndex
      var contents = page.contents
      let incoming = carry.layers.first?.strokes ?? []
      while contents.layers.count <= layer, !incoming.isEmpty {
        contents.layers.append(Layer(name: source.layers[layer].name))
      }
      // Below the first page everything moves: the press is above the whole page.
      let pivot = isFirst ? y : -Double.infinity
      if contents.layers.indices.contains(layer) {
        contents.layers[layer].strokes =
          VerticalSpace.shifted(
            contents.layers[layer].strokes, at: pivot, by: amount, above: above) + incoming
      }
      contents.textBoxes = VerticalSpace.shifted(
        contents.textBoxes, at: pivot, by: amount, above: above)
      contents.images = VerticalSpace.shifted(contents.images, at: pivot, by: amount, above: above)
      contents.formulas = VerticalSpace.shifted(
        contents.formulas, at: pivot, by: amount, above: above)
      contents.textBoxes += carry.textBoxes
      contents.images += carry.images
      contents.formulas += carry.formulas
      carry =
        flows
        ? Self.overflow(of: &contents, layer: layer, height: page.size.height)
        : Page.Contents(layers: [], textBoxes: [], images: [], formulas: [])
      if contents != page.contents {
        page.clearSelection()
        page.replaceContents(with: contents, actionName: "Insert Space")
      }
      index += 1
    } while flows && (index < pages.count || !Self.isEmpty(carry))
    undoManager?.setActionName(localized("Insert Space"))
    return true
  }

  /// Takes out of `contents` what starts below the page's bottom, moved up by one page height
  /// for the next page; its single layer holds the strokes of layer position `layer`.
  private static func overflow(of contents: inout Page.Contents, layer: Int, height: Double)
    -> Page.Contents
  {
    let wrap = StrokeTransform(translateX: 0, translateY: -height)
    var out = Page.Contents(layers: [Layer()], textBoxes: [], images: [], formulas: [])
    guard contents.layers.indices.contains(layer) else { return out }
    contents.layers[layer].strokes.removeAll { stroke in
      guard let top = stroke.bounds?.minY, top >= height else { return false }
      out.layers[0].strokes.append(stroke.transformed(by: wrap))
      return true
    }
    contents.textBoxes.removeAll { box in
      guard box.bounds.minY >= height else { return false }
      var moved = box
      moved.y -= height
      out.textBoxes.append(moved)
      return true
    }
    contents.images.removeAll { image in
      guard image.rect.minY >= height else { return false }
      var moved = image
      moved.rect = image.rect.offsetBy(dx: 0, dy: -height)
      out.images.append(moved)
      return true
    }
    contents.formulas.removeAll { formula in
      guard formula.rect.minY >= height else { return false }
      var moved = formula
      moved.rect = formula.rect.offsetBy(dx: 0, dy: -height)
      out.formulas.append(moved)
      return true
    }
    return out
  }

  private static func isEmpty(_ contents: Page.Contents) -> Bool {
    contents.layers.allSatisfy(\.strokes.isEmpty) && contents.textBoxes.isEmpty
      && contents.images.isEmpty && contents.formulas.isEmpty
  }
}
