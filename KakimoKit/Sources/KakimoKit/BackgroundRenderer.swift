import CoreGraphics

/// Draws a page's paper with Core Graphics, in the page's own coordinates (points, origin at
/// the top left), under the strokes.
public enum BackgroundRenderer {
  /// The thinnest the pattern lines are drawn on screen, in device pixels, so that they stay
  /// visible when the page is zoomed far out.
  private static let minimumDevicePixels = 1.0
  /// The pattern line width at 100 % zoom, in points.
  private static let baseLineWidth = 0.5
  /// The distance of a ruled margin line from the left edge, in ruled spacings.
  private static let marginInSpacings = 8.0
  /// The margin line color.
  private static let marginColor = [0.86, 0.45, 0.45, 1.0]

  /// Draws the paper and its pattern.
  ///
  /// - Parameters:
  ///   - background: The paper to draw.
  ///   - size: The page size.
  ///   - context: The context to draw into, with the page's top-left orientation.
  ///   - zoom: The zoom factor the context is shown at (1 is 100 %), which keeps lines at least
  ///     one device pixel wide and drops the pattern when it would be denser than the screen.
  ///   - dirtyRect: The region being redrawn, or `nil` for the whole page.
  public static func draw(
    _ background: PageBackground, size: PageSize, in context: CGContext, zoom: Double = 1,
    dirtyRect: CGRect? = nil
  ) {
    let page = CGRect(x: 0, y: 0, width: size.width, height: size.height)
    let area = dirtyRect.map { $0.intersection(page) } ?? page
    guard !area.isNull, !area.isEmpty else { return }

    context.saveGState()
    defer { context.restoreGState() }
    context.clip(to: area)
    context.setFillColor(
      color(background.isHidden ? PageBackground.whitePaper : background.paperColor))
    context.fill(area)
    if background.isHidden { return }

    let zoom = max(zoom, 0.01)
    // Below two device pixels between lines the pattern is a smear, not a pattern.
    guard background.spacing * zoom >= 2 else { return }
    let width = max(baseLineWidth, minimumDevicePixels / zoom)
    context.setLineWidth(width)
    context.setStrokeColor(color(background.lineColor))
    context.setFillColor(color(background.lineColor))
    let spacing = background.spacing

    switch background.style {
    case .plain:
      break
    case .ruled:
      horizontalLines(spacing: spacing, size: size, area: area, in: context)
    case .ruledWithMargin:
      horizontalLines(spacing: spacing, size: size, area: area, in: context)
      let x = spacing * marginInSpacings
      if x < size.width {
        context.setStrokeColor(color(marginColor))
        context.move(to: CGPoint(x: x, y: 0))
        context.addLine(to: CGPoint(x: x, y: size.height))
        context.strokePath()
      }
    case .grid:
      horizontalLines(spacing: spacing, size: size, area: area, in: context)
      verticalLines(spacing: spacing, size: size, area: area, in: context)
    case .dots:
      dots(spacing: spacing, radius: max(width, 0.5 / zoom * 1.5), area: area, in: context)
    case .isometric:
      isometric(spacing: spacing, size: size, area: area, in: context)
    case .isometricDots:
      isometricDots(spacing: spacing, radius: max(width, 0.5 / zoom * 1.5), area: area, in: context)
    }
  }

  /// Horizontal lines, the first one a spacing below the top edge.
  private static func horizontalLines(
    spacing: Double, size: PageSize, area: CGRect, in context: CGContext
  ) {
    let first = max(1, Int((area.minY / spacing).rounded(.down)))
    let last = Int((area.maxY / spacing).rounded(.up))
    guard first <= last else { return }
    for row in first...last {
      let y = Double(row) * spacing
      guard y < size.height else { break }
      context.move(to: CGPoint(x: 0, y: y))
      context.addLine(to: CGPoint(x: size.width, y: y))
    }
    context.strokePath()
  }

  /// Vertical lines, the first one a spacing from the left edge.
  private static func verticalLines(
    spacing: Double, size: PageSize, area: CGRect, in context: CGContext
  ) {
    let first = max(1, Int((area.minX / spacing).rounded(.down)))
    let last = Int((area.maxX / spacing).rounded(.up))
    guard first <= last else { return }
    for column in first...last {
      let x = Double(column) * spacing
      guard x < size.width else { break }
      context.move(to: CGPoint(x: x, y: 0))
      context.addLine(to: CGPoint(x: x, y: size.height))
    }
    context.strokePath()
  }

  /// Dots on the grid's crossings.
  private static func dots(
    spacing: Double, radius: Double, area: CGRect, in context: CGContext
  ) {
    let firstColumn = max(1, Int((area.minX / spacing).rounded(.down)))
    let lastColumn = Int((area.maxX / spacing).rounded(.up))
    let firstRow = max(1, Int((area.minY / spacing).rounded(.down)))
    let lastRow = Int((area.maxY / spacing).rounded(.up))
    guard firstColumn <= lastColumn, firstRow <= lastRow else { return }
    for row in firstRow...lastRow {
      for column in firstColumn...lastColumn {
        let x = Double(column) * spacing
        let y = Double(row) * spacing
        context.fillEllipse(
          in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
      }
    }
  }

  /// Dots on the crossings of the isometric lines: columns `spacing * cos(30°)` apart, the
  /// dots of a column `spacing` apart and those of the next column half a spacing lower.
  private static func isometricDots(
    spacing: Double, radius: Double, area: CGRect, in context: CGContext
  ) {
    let columnStep = spacing * 3.0.squareRoot() / 2
    let firstColumn = max(1, Int((area.minX / columnStep).rounded(.down)))
    let lastColumn = Int((area.maxX / columnStep).rounded(.up))
    let firstRow = Int((area.minY / spacing).rounded(.down)) - 1
    let lastRow = Int((area.maxY / spacing).rounded(.up))
    guard firstColumn <= lastColumn, firstRow <= lastRow else { return }
    for column in firstColumn...lastColumn {
      let x = Double(column) * columnStep
      let shift = column % 2 == 0 ? 0 : spacing / 2
      for row in firstRow...lastRow {
        let y = Double(row) * spacing + shift
        guard y > 0 else { continue }
        context.fillEllipse(
          in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
      }
    }
  }

  /// Draws the paper of a page the way every view and export shows it: the PDF page on plain
  /// white when there is one, the pattern otherwise, and nothing but white when the paper is
  /// hidden.
  ///
  /// - Parameters:
  ///   - background: The page's paper.
  ///   - pdfPage: The PDF page behind the page, if any.
  ///   - size: The page size.
  ///   - context: The context to draw into, with the page's top-left orientation.
  ///   - zoom: The zoom factor the context is shown at.
  ///   - dirtyRect: The region being redrawn, or `nil` for the whole page.
  public static func drawPaper(
    _ background: PageBackground, pdfPage: CGPDFPage?, size: PageSize, in context: CGContext,
    zoom: Double = 1, dirtyRect: CGRect? = nil
  ) {
    guard let pdfPage, !background.isHidden else {
      draw(background, size: size, in: context, zoom: zoom, dirtyRect: dirtyRect)
      return
    }
    // The PDF brings its own ruling; only the paper color shows through its transparency.
    draw(.plain, size: size, in: context, zoom: zoom, dirtyRect: dirtyRect)
    PDFBackground.draw(pdfPage, size: size, in: context, dirtyRect: dirtyRect)
  }

  /// Three families of lines: vertical, and rising and falling at 30° from the horizontal,
  /// which form the triangles of isometric paper.
  private static func isometric(
    spacing: Double, size: PageSize, area: CGRect, in context: CGContext
  ) {
    // Vertical lines are `spacing * cos(30°)` apart so that the triangles are equilateral.
    let columnStep = spacing * 3.0.squareRoot() / 2
    let firstColumn = max(1, Int((area.minX / columnStep).rounded(.down)))
    let lastColumn = Int((area.maxX / columnStep).rounded(.up))
    if firstColumn <= lastColumn {
      for column in firstColumn...lastColumn {
        let x = Double(column) * columnStep
        guard x < size.width else { break }
        context.move(to: CGPoint(x: x, y: 0))
        context.addLine(to: CGPoint(x: x, y: size.height))
      }
    }
    // Diagonals at ±30° (slope 1/√3) start `spacing` apart on the left edge, both families from
    // the same offsets, so that they meet the vertical lines at shared points whatever the
    // page width.
    let slope = 1 / 3.0.squareRoot()
    let rise = size.width * slope
    // Offsets wide enough for a line of either family to cross the area.
    let firstOffset = Int(((area.minY - rise) / spacing).rounded(.down))
    let lastOffset = Int(((area.maxY + rise) / spacing).rounded(.up))
    guard firstOffset <= lastOffset else { return }
    for offset in firstOffset...lastOffset {
      let y0 = Double(offset) * spacing
      context.move(to: CGPoint(x: 0, y: y0))
      context.addLine(to: CGPoint(x: size.width, y: y0 + rise))
      context.move(to: CGPoint(x: 0, y: y0))
      context.addLine(to: CGPoint(x: size.width, y: y0 - rise))
    }
    context.strokePath()
  }

  private static func color(_ components: [Double]) -> CGColor {
    CGColor(
      srgbRed: components[0], green: components[1], blue: components[2], alpha: components[3])
  }
}

/// Draws the paper of a page for an export, honoring what the export keeps of it.
enum PaperExport {
  /// Draws the paper, the PDF page, both or nothing.
  ///
  /// - Parameters:
  ///   - page: The page.
  ///   - pdfPage: The PDF page behind it, if any.
  ///   - background: What to keep: all, the color and PDF without pattern, or nothing.
  ///   - context: The context to draw into, with the page's top-left orientation.
  @MainActor
  static func draw(
    _ page: Page, pdfPage: CGPDFPage?, background: ExportBackground, in context: CGContext
  ) {
    switch background {
    case .all:
      BackgroundRenderer.drawPaper(
        page.background, pdfPage: pdfPage, size: page.size, in: context)
    case .noRuling:
      var paper = page.background
      paper.style = .plain
      BackgroundRenderer.drawPaper(paper, pdfPage: pdfPage, size: page.size, in: context)
    case .none:
      break
    }
  }
}
