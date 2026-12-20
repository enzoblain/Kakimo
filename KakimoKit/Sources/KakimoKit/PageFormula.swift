import CoreGraphics
import Foundation

/// A LaTeX formula placed on a page. It keeps its source, so it can be edited again, and the
/// PDF TeX made from it, stored as an attachment, so the document opens and exports without
/// TeX installed.
public struct PageFormula: Identifiable, Hashable, Sendable, Codable {
  /// Identifies the formula on its page.
  public let id: UUID
  /// The math, without the surrounding `$`.
  public var source: String
  /// The extra LaTeX packages the formula loads, such as `mathtools`.
  public var packages: [String]
  /// Where the formula is drawn, in the page's coordinates (points, origin at the top left).
  public var rect: CGRect
  /// The color, as red, green, blue and alpha in 0...1.
  public var color: [Double]
  /// The size of the formula's text, in points.
  public var fontSize: Double
  /// The file name of the cached PDF in the document's attachments.
  public var attachment: String
  /// The rotation around the center of ``rect``, in radians, clockwise on screen.
  public var angle: Double

  /// The smallest upright rectangle holding the formula once rotated.
  public var frame: CGRect { rect.rotatedBounds(by: angle) }

  /// The font size new formulas get, in points.
  public static let defaultFontSize = 18.0

  /// Creates a placed formula.
  ///
  /// - Parameters:
  ///   - id: The identity; a new one by default.
  ///   - source: The math, without the surrounding `$`.
  ///   - packages: The extra packages it loads.
  ///   - rect: Where it is drawn, in page coordinates.
  ///   - color: Red, green, blue and alpha in 0...1.
  ///   - fontSize: The size of its text, in points; at least 1.
  ///   - attachment: The file name of the cached PDF in the attachments.
  ///   - angle: The rotation around its center, in radians.
  public init(
    id: UUID = UUID(), source: String, packages: [String] = [], rect: CGRect,
    color: [Double] = [0, 0, 0, 1], fontSize: Double = PageFormula.defaultFontSize,
    attachment: String, angle: Double = 0
  ) {
    self.id = id
    self.source = source
    self.packages = packages
    self.rect = rect
    self.color = color
    self.fontSize = max(fontSize, 1)
    self.attachment = attachment
    self.angle = angle
  }
}

/// Draws the formulas of a page.
public enum FormulaRenderer {
  /// Opens the first page of a cached formula PDF.
  ///
  /// - Parameter data: The bytes of the PDF.
  /// - Returns: The page, or `nil` if the data is not a PDF with a page.
  static func page(of data: Data) -> CGPDFPage? {
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGPDFDocument(provider)?.page(at: 1)
  }

  /// Draws formulas, in order, each filling its rectangle, as vectors.
  ///
  /// - Parameters:
  ///   - formulas: The formulas to draw.
  ///   - source: Finds the cached PDF page of an attachment name; a formula it cannot find is
  ///     skipped, so a missing attachment never blocks the page.
  ///   - context: The context to draw into, with the page's top-left orientation.
  public static func draw(
    _ formulas: [PageFormula], source: (String) -> CGPDFPage?, in context: CGContext
  ) {
    for formula in formulas {
      guard let page = source(formula.attachment) else { continue }
      let box = page.getBoxRect(.mediaBox)
      guard box.width > 0, box.height > 0 else { continue }
      context.saveGState()
      context.rotate(around: CGPoint(x: formula.rect.midX, y: formula.rect.midY), by: formula.angle)
      // The PDF page is y-up; flip around the rectangle to keep the formula upright.
      context.translateBy(x: formula.rect.minX, y: formula.rect.maxY)
      context.scaleBy(x: formula.rect.width / box.width, y: -formula.rect.height / box.height)
      context.translateBy(x: -box.minX, y: -box.minY)
      context.drawPDFPage(page)
      context.restoreGState()
    }
  }
}
