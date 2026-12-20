import CoreGraphics

/// Finds pages on the canvas and steps between them, without any view code.
public enum PageNavigation {
  /// The page under a point of the canvas, which is how scrolling decides the current page.
  ///
  /// The layout is the one the canvas draws: rows of pages top-aligned, separated and
  /// surrounded by `margin`, each row centered sideways in a canvas at least `canvasWidth`
  /// wide, or one horizontal strip when `horizontal` is set.
  ///
  /// - Parameters:
  ///   - point: A point in canvas coordinates, from its top leading corner.
  ///   - rows: The page indices of each row, as ``PageLayout/rows(pageCount:)`` returns them.
  ///   - sizes: The size of every page at 100 %.
  ///   - zoom: The zoom the pages are drawn at.
  ///   - margin: The gap between pages and rows, in points.
  ///   - outerMargin: The space between the canvas edge and the pages; `margin` when `nil`.
  ///   - canvasWidth: The width of the canvas, which rows are centered in.
  ///   - horizontal: Whether the pages sit in one strip that scrolls sideways.
  /// - Returns: The page whose box holds the point, or the nearest one when it falls in a gap
  ///   or outside the pages; `nil` for a document without pages.
  public static func page(
    at point: CGPoint, rows: [[Int]], sizes: [PageSize], zoom: Double, margin: Double,
    outerMargin: Double? = nil, canvasWidth: Double, horizontal: Bool
  ) -> Int? {
    let outer = outerMargin ?? margin
    guard !rows.isEmpty, sizes.count == rows.reduce(0, { $0 + $1.count }) else { return nil }
    if horizontal {
      let strip =
        rows[0].reduce(0.0) { $0 + sizes[$1].width * zoom }
        + margin * Double(rows[0].count - 1)
      // The strip is centered when it is narrower than the canvas.
      var left = max((canvasWidth - strip) / 2, outer)
      var best = rows[0][0]
      for index in rows[0] {
        let width = sizes[index].width * zoom
        // A page owns the gap after it, so a point between pages picks the one before.
        if point.x >= left { best = index }
        left += width + margin
      }
      return best
    }
    var top = outer
    var chosen = rows[0]
    for row in rows {
      if point.y >= top { chosen = row }
      top += (row.map { sizes[$0].height }.max() ?? 0) * zoom + margin
    }
    let rowWidth =
      chosen.reduce(0.0) { $0 + sizes[$1].width * zoom } + margin * Double(chosen.count - 1)
    var left = max((canvasWidth - rowWidth) / 2, outer)
    var best = chosen[0]
    for index in chosen {
      if point.x >= left { best = index }
      left += sizes[index].width * zoom + margin
    }
    return best
  }

  /// The nearest annotated page in a direction.
  ///
  /// - Parameters:
  ///   - current: The page to start from.
  ///   - annotated: Whether each page has content of its own, in page order.
  ///   - forward: `true` to look at the pages after `current`, `false` for those before.
  /// - Returns: The index of the nearest annotated page, or `nil` if there is none that way.
  public static func annotatedPage(
    from current: Int, annotated: [Bool], forward: Bool
  ) -> Int? {
    let candidates =
      forward
      ? Array((current + 1)..<max(annotated.count, current + 1))
      : Array((0..<max(min(current, annotated.count), 0)).reversed())
    return candidates.first { annotated[$0] }
  }
}
