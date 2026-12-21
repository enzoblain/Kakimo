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
  /// The page with only the layers from the bottom one up to this one, so that a series of
  /// images reveals the page layer by layer.
  case layersThrough(Layer.ID)
}

extension ImageExportScope {
  /// Whether the scope is one layer alone, without paper, pictures or text.
  var isSingleLayer: Bool {
    if case .layer = self { true } else { false }
  }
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
  ///   - background: What to keep of the paper.
  ///   - images: Finds the decoded picture of an attachment name (see ``Document/image(named:)``).
  ///     Required, so no caller can leave the page's pictures out by accident.
  ///   - formulas: Finds the cached PDF page of a formula (see ``Document/formulaPage(named:)``).
  /// - Returns: The PNG bytes, or `nil` if the layer does not exist or the image cannot be made.
  @MainActor
  public static func png(
    of page: Page, pdfPage: CGPDFPage? = nil, scope: ImageExportScope = .page,
    scale: Double = 2, background: ExportBackground = .all, images: (String) -> CGImage?,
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
    drawContents(
      page, layers: layers, pdfPage: pdfPage, scope: scope, background: background,
      images: images, formulas: formulas, in: context)
    guard let image = context.makeImage() else { return nil }
    return encodePNG(image)
  }

  /// Draws what a scope keeps of a page into a context in page orientation.
  ///
  /// Kept out of line, with the layers' strokes drawn as one list: inlined into `png` or
  /// its callers, or with one stroke loop per layer, the stroke drawing crashes Swift 6.4's
  /// release optimizer (LoopInvariantCodeMotion).
  @MainActor @inline(never)
  private static func drawContents(
    _ page: Page, layers: [Layer], pdfPage: CGPDFPage?, scope: ImageExportScope,
    background: ExportBackground, images: (String) -> CGImage?,
    formulas: (String) -> CGPDFPage?, in context: CGContext
  ) {
    if !scope.isSingleLayer {
      PaperExport.draw(page, pdfPage: pdfPage, background: background, in: context)
      HighlightRenderer.draw(page.highlights, in: context)
      ImageRenderer.draw(page.images, source: images, in: context)
      FormulaRenderer.draw(page.formulas, source: formulas, in: context)
    }
    StrokeRenderer.draw(
      layers.flatMap(\.strokes), in: context,
      whiteout: page.background.whiteoutColor(showsPDF: pdfPage != nil))
    if !scope.isSingleLayer { TextRenderer.draw(page.textBoxes, in: context) }
  }

  /// Writes a page as an SVG document.
  ///
  /// Strokes are `<path>` elements in their own pen's color, one filled outline each (after a
  /// second one for a pen's fill), grouped in one `<g>` per layer, so the result stays sharp at
  /// any size and editable in a vector editor; highlighter strokes multiply as on screen. The
  /// paper and a PDF page behind the strokes are embedded as one picture, since SVG has no
  /// equivalent of ruled and grid papers. Pictures and formulas are embedded as one transparent
  /// picture over the highlights; text boxes are `<text>` elements, one per line, over the
  /// strokes.
  ///
  /// - Parameters:
  ///   - page: The page to export.
  ///   - pdfPage: The PDF page behind it, if any (see ``Document/pdfPage(of:)``).
  ///   - scope: The whole page, or one layer.
  ///   - background: What to keep of the paper.
  ///   - images: Finds the decoded picture of an attachment name (see ``Document/image(named:)``).
  ///   - formulas: Finds the cached PDF page of a formula (see ``Document/formulaPage(named:)``).
  /// - Returns: The SVG text, or `nil` if the layer does not exist.
  @MainActor
  public static func svg(
    of page: Page, pdfPage: CGPDFPage? = nil, scope: ImageExportScope = .page,
    background: ExportBackground = .all, images: (String) -> CGImage? = { _ in nil },
    formulas: (String) -> CGPDFPage? = { _ in nil }
  ) -> String? {
    guard let layers = layers(of: page, scope: scope) else { return nil }
    let w = number(page.size.width)
    let h = number(page.size.height)
    var out = """
      <?xml version="1.0" encoding="UTF-8"?>
      <svg xmlns="http://www.w3.org/2000/svg" width="\(w)" height="\(h)" viewBox="0 0 \(w) \(h)">

      """
    if !scope.isSingleLayer {
      if background != .none,
        let paper = paperPNG(of: page, pdfPage: pdfPage, background: background)
      {
        out += """
          <image x="0" y="0" width="\(w)" height="\(h)" \
          href="data:image/png;base64,\(paper.base64EncodedString())"/>

          """
      } else if background != .none {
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
      if !page.images.isEmpty || !page.formulas.isEmpty,
        let overlay = StrokeRenderer.makeImage(
          size: page.size, scale: 2,
          draw: {
            ImageRenderer.draw(page.images, source: images, in: $0)
            FormulaRenderer.draw(page.formulas, source: formulas, in: $0)
          }, clearsToWhite: false), let png = encodePNG(overlay)
      {
        out += """
          <image x="0" y="0" width="\(w)" height="\(h)" \
          href="data:image/png;base64,\(png.base64EncodedString())"/>

          """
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
    if !scope.isSingleLayer {
      for box in page.textBoxes where !box.text.isEmpty { out += textElement(box) }
    }
    out += "</svg>\n"
    return out
  }

  // MARK: Helpers

  /// A text box as one `<g>` of `<text>` lines, turned around the box's center like on screen.
  private static func textElement(_ box: TextBox) -> String {
    let rect = box.bounds
    let c = box.color.count == 4 ? box.color : [0, 0, 0, 1]
    let anchor: String
    let edge: Double
    switch box.alignment {
    case .center: (anchor, edge) = ("middle", rect.width / 2)
    case .right: (anchor, edge) = ("end", rect.width)
    case .left, .justified: (anchor, edge) = ("start", 0)
    }
    let degrees = box.angle * 180 / .pi
    var out = """
      <g transform="rotate(\(number(degrees)) \(number(rect.midX)) \(number(rect.midY))) \
      translate(\(number(rect.minX)) \(number(rect.minY)))" \
      font-family="\(escape(box.fontName))" font-size="\(number(box.size))" \
      font-weight="\(box.isBold ? "bold" : "normal")" \
      font-style="\(box.isItalic ? "italic" : "normal")" fill="\(hex(c))" \
      fill-opacity="\(number(c[3]))" text-anchor="\(anchor)" xml:space="preserve">

      """
    for line in TextRenderer.lines(of: box) {
      // With an anchor the reference is the box's edge or center, not the line's own start.
      let x = anchor == "start" ? line.x : edge
      out += """
        <text x="\(number(x))" y="\(number(line.baseline))">\(escape(line.text))</text>

        """
    }
    return out + "</g>\n"
  }

  /// The layers to draw, bottom to top, or `nil` if the scope names a missing layer.
  @MainActor
  private static func layers(of page: Page, scope: ImageExportScope) -> [Layer]? {
    switch scope {
    case .page: page.layers.filter(\.isVisible)
    case .layer(let id): page.layers.first { $0.id == id }.map { [$0] }
    case .layersThrough(let id):
      page.layers.firstIndex { $0.id == id }.map { Array(page.layers[...$0].filter(\.isVisible)) }
    }
  }

  /// The paper as a PNG, or `nil` when it is plain white and a rectangle says as much.
  @MainActor
  private static func paperPNG(
    of page: Page, pdfPage: CGPDFPage?, background: ExportBackground
  ) -> Data? {
    if pdfPage == nil && page.background == .plain { return nil }
    guard
      let image = StrokeRenderer.makeImage(
        size: page.size, scale: 2,
        draw: { PaperExport.draw(page, pdfPage: pdfPage, background: background, in: $0) })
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
