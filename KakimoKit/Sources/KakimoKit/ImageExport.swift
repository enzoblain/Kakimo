import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What an image export draws of a page.
public enum ImageExportScope: Hashable, Sendable {
  /// The whole page as it appears on screen: paper, highlights and every visible layer.
  case page
  /// One layer's strokes alone, on a transparent background, so layers can be recomposed.
  case layer(Layer.ID)
}

/// Writes pages as PNG and SVG images, whole or layer by layer.
public enum ImageExporter {
  /// Renders a page as a PNG.
  ///
  /// - Parameters:
  ///   - page: The page to export.
  ///   - pdfPage: The PDF page behind it, if any (see ``Document/pdfPage(of:)``).
  ///   - scope: The whole page, or one layer.
  ///   - scale: Pixels per point.
  ///   - images: Finds the decoded picture of an attachment name (see ``Document/image(named:)``).
  ///     Required, so no caller can leave the page's pictures out by accident.
  ///   - formulas: Finds the cached PDF page of a formula (see ``Document/formulaPage(named:)``).
  /// - Returns: The PNG bytes, or `nil` if the layer does not exist or the image cannot be made.
  @MainActor
  public static func png(
    of page: Page, pdfPage: CGPDFPage? = nil, scope: ImageExportScope = .page,
    scale: Double = 2, images: (String) -> CGImage?,
    formulas: (String) -> CGPDFPage? = { _ in nil }
  ) -> Data? {
    guard let layers = layers(of: page, scope: scope) else { return nil }
    let width = Int((page.size.width * scale).rounded(.up))
    let height = Int((page.size.height * scale).rounded(.up))
    guard width > 0, height > 0,
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    // Flip to the page's top-left origin.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    if scope == .page {
      drawPaper(of: page, pdfPage: pdfPage, in: context)
      HighlightRenderer.draw(page.highlights, in: context)
      ImageRenderer.draw(page.images, source: images, in: context)
      FormulaRenderer.draw(page.formulas, source: formulas, in: context)
    }
    let whiteout = page.background.whiteoutColor(showsPDF: pdfPage != nil)
    for layer in layers {
      StrokeRenderer.draw(layer.strokes, in: context, whiteout: whiteout)
    }
    if scope == .page { TextRenderer.draw(page.textBoxes, in: context) }
    guard let image = context.makeImage() else { return nil }
    return encodePNG(image)
  }

  /// Writes a page as an SVG document.
  ///
  /// Strokes are `<path>` elements in their own pen's color, one filled outline each (after a
  /// second one for a pen's fill), grouped in one `<g>` per layer, so the result stays sharp at
  /// any size and editable in a vector editor; highlighter strokes multiply as on screen. The
  /// paper and a PDF page behind the strokes are embedded as one picture, since SVG has no
  /// equivalent of ruled and grid papers.
  ///
  /// - Parameters:
  ///   - page: The page to export.
  ///   - pdfPage: The PDF page behind it, if any (see ``Document/pdfPage(of:)``).
  ///   - scope: The whole page, or one layer.
  /// - Returns: The SVG text, or `nil` if the layer does not exist.
  @MainActor
  public static func svg(
    of page: Page, pdfPage: CGPDFPage? = nil, scope: ImageExportScope = .page
  ) -> String? {
    guard let layers = layers(of: page, scope: scope) else { return nil }
    let w = number(page.size.width)
    let h = number(page.size.height)
    var out = """
      <?xml version="1.0" encoding="UTF-8"?>
      <svg xmlns="http://www.w3.org/2000/svg" width="\(w)" height="\(h)" viewBox="0 0 \(w) \(h)">

      """
    if scope == .page {
      if let paper = paperPNG(of: page, pdfPage: pdfPage) {
        out += """
          <image x="0" y="0" width="\(w)" height="\(h)" \
          href="data:image/png;base64,\(paper.base64EncodedString())"/>

          """
      } else {
        out += "<rect width=\"\(w)\" height=\"\(h)\" fill=\"#ffffff\"/>\n"
      }
      for highlight in page.highlights where highlight.color.count == 4 {
        let c = highlight.color
        for r in highlight.rects {
          out += """
            <rect x="\(number(r.minX))" y="\(number(r.minY))" width="\(number(r.width))" \
            height="\(number(r.height))" fill="\(hex(c))" fill-opacity="\(number(c[3]))" \
            style="mix-blend-mode:multiply"/>

            """
        }
      }
    }
    let whiteout = page.background.whiteoutColor(showsPDF: pdfPage != nil)
    for layer in layers {
      out += "<g id=\"layer-\(layer.id.uuidString)\" data-name=\"\(escape(layer.name))\">\n"
      for stroke in layer.strokes {
        let pen = stroke.pen
        guard let path = StrokeRenderer.outlinePath(of: stroke, pen: pen) else { continue }
        let c = pen.renderedColor(whiteout: whiteout)
        let blend = pen.kind == .highlighter ? #" style="mix-blend-mode:multiply""# : ""
        if let area = StrokeRenderer.fillAreaPath(of: stroke, pen: pen) {
          out += """
            <path d="\(pathData(area))" fill="\(hex(c))" fill-opacity="\(number(pen.fill))"\(blend)/>

            """
        }
        out += """
          <path d="\(pathData(path))" fill="\(hex(c))" fill-opacity="\(number(c[3]))"\(blend)/>

          """
      }
      out += "</g>\n"
    }
    out += "</svg>\n"
    return out
  }

  // MARK: Helpers

  /// The layers to draw, bottom to top, or `nil` if the scope names a missing layer.
  @MainActor
  private static func layers(of page: Page, scope: ImageExportScope) -> [Layer]? {
    switch scope {
    case .page: page.layers.filter(\.isVisible)
    case .layer(let id): page.layers.first { $0.id == id }.map { [$0] }
    }
  }

  @MainActor
  private static func drawPaper(of page: Page, pdfPage: CGPDFPage?, in context: CGContext) {
    if let pdfPage {
      BackgroundRenderer.draw(.plain, size: page.size, in: context)
      PDFBackground.draw(pdfPage, size: page.size, in: context)
    } else {
      BackgroundRenderer.draw(page.background, size: page.size, in: context)
    }
  }

  /// The paper as a PNG, or `nil` when it is plain white and a rectangle says as much.
  @MainActor
  private static func paperPNG(of page: Page, pdfPage: CGPDFPage?) -> Data? {
    if pdfPage == nil && page.background == .plain { return nil }
    guard
      let image = StrokeRenderer.makeImage(
        size: page.size, scale: 2, draw: { drawPaper(of: page, pdfPage: pdfPage, in: $0) })
    else { return nil }
    return encodePNG(image)
  }

  private static func encodePNG(_ image: CGImage) -> Data? {
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        data, UTType.png.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
  }

  /// The SVG path data of a path, with absolute commands.
  private static func pathData(_ path: CGPath) -> String {
    var parts: [String] = []
    path.applyWithBlock { pointer in
      let element = pointer.pointee
      let p = element.points
      switch element.type {
      case .moveToPoint: parts.append("M\(number(p[0].x)) \(number(p[0].y))")
      case .addLineToPoint: parts.append("L\(number(p[0].x)) \(number(p[0].y))")
      case .addQuadCurveToPoint:
        parts.append("Q\(number(p[0].x)) \(number(p[0].y)) \(number(p[1].x)) \(number(p[1].y))")
      case .addCurveToPoint:
        parts.append(
          "C\(number(p[0].x)) \(number(p[0].y)) \(number(p[1].x)) \(number(p[1].y)) "
            + "\(number(p[2].x)) \(number(p[2].y))")
      case .closeSubpath: parts.append("Z")
      @unknown default: break
      }
    }
    return parts.joined()
  }

  /// A coordinate with at most three decimals, without trailing zeros.
  private static func number(_ value: Double) -> String {
    let rounded = (value * 1000).rounded() / 1000
    return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
  }

  private static func hex(_ color: [Double]) -> String {
    func byte(_ v: Double) -> String {
      String(format: "%02x", Int((min(max(v, 0), 1) * 255).rounded()))
    }
    return "#" + byte(color[0]) + byte(color[1]) + byte(color[2])
  }

  private static func escape(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
  }
}
