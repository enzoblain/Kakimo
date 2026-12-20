import CoreGraphics
import Foundation

/// A highlight over text of a page: one rectangle per line of text, in the page's coordinates
/// (points, origin at the top left). It is an annotation of the page, saved with it, so it
/// survives whatever happens to the PDF underneath.
public struct Highlight: Identifiable, Hashable, Sendable {
  /// Identifies the highlight on its page.
  public let id: UUID
  /// The highlighted areas, one per line of text.
  public var rects: [CGRect]
  /// The color, as red, green, blue and alpha in 0...1.
  public var color: [Double]

  /// The color new highlights get: yellow.
  public static let defaultColor: [Double] = [1, 0.92, 0, 1]

  /// Creates a highlight.
  ///
  /// - Parameters:
  ///   - id: The identity; a new one by default.
  ///   - rects: The highlighted areas, in page coordinates.
  ///   - color: Red, green, blue and alpha in 0...1; yellow by default.
  public init(id: UUID = UUID(), rects: [CGRect], color: [Double] = Highlight.defaultColor) {
    self.id = id
    self.rects = rects
    self.color = color
  }
}

/// Draws highlights over the page's paper, under the strokes.
public enum HighlightRenderer {
  /// Draws highlights with a multiply blend, so the text under them stays readable.
  ///
  /// - Parameters:
  ///   - highlights: The highlights to draw.
  ///   - context: The context to draw into, with the page's top-left orientation.
  public static func draw(_ highlights: [Highlight], in context: CGContext) {
    guard !highlights.isEmpty else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.setBlendMode(.multiply)
    for highlight in highlights where highlight.color.count == 4 {
      let c = highlight.color
      context.setFillColor(CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: c[3]))
      context.fill(highlight.rects)
    }
  }
}
