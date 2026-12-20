import CoreGraphics
import CoreText
import Foundation

/// A block of text placed on a page: a left edge, a top edge and a width, with the text
/// wrapped inside. Its height follows from the text, so it is not stored.
///
/// It is an annotation of the page, saved with it and exported to PDF as real text.
public struct TextBox: Identifiable, Hashable, Sendable, Codable {
  /// How the lines sit between the box's edges.
  public enum Alignment: String, Codable, CaseIterable, Sendable {
    case left, center, right, justified
  }

  /// Identifies the box on its page.
  public let id: UUID
  /// The text; line breaks start new lines.
  public var text: String
  /// The left edge, in page points.
  public var x: Double
  /// The top edge, in page points.
  public var y: Double
  /// The width the text wraps in, in page points.
  public var width: Double
  /// The PostScript or family name of the font. A name the system does not know falls back to
  /// Helvetica.
  public var fontName: String
  /// The font size, in points.
  public var size: Double
  /// Whether the text is bold, when the font has a bold face.
  public var isBold: Bool
  /// Whether the text is italic, when the font has an italic face.
  public var isItalic: Bool
  /// How the lines are aligned.
  public var alignment: Alignment
  /// The color, as red, green, blue and alpha in 0...1.
  public var color: [Double]
  /// The address the box opens when clicked, or `nil`. Kept as typed by the user after
  /// ``ObjectLink/normalized(_:)``.
  public var link: String?
  /// The rotation around the box's center, in radians, clockwise on screen.
  public var angle: Double

  /// The font new boxes get.
  public static let defaultFontName = "Helvetica"
  /// The width new boxes get, in points.
  public static let defaultWidth: Double = 200

  /// Creates a text box. Out-of-range values are clamped: a size under 1 point and a width
  /// under 10 points would make the text unreadable or unwrappable.
  public init(
    id: UUID = UUID(), text: String = "", x: Double, y: Double,
    width: Double = TextBox.defaultWidth, fontName: String = TextBox.defaultFontName,
    size: Double = 14, isBold: Bool = false, alignment: Alignment = .left,
    color: [Double] = [0, 0, 0, 1], link: String? = nil, isItalic: Bool = false,
    angle: Double = 0
  ) {
    self.id = id
    self.text = text
    self.x = x
    self.y = y
    self.width = max(width, 10)
    self.fontName = fontName
    self.size = max(size, 1)
    self.isBold = isBold
    self.alignment = alignment
    self.color = color
    self.link = link
    self.isItalic = isItalic
    self.angle = angle
  }

  /// The box's rectangle on the page before it is rotated, with the height the text needs.
  public var bounds: CGRect {
    CGRect(x: x, y: y, width: width, height: TextRenderer.height(of: self))
  }

  /// The smallest upright rectangle holding the box once rotated: what selection frames and
  /// hit tests use.
  public var frame: CGRect { bounds.rotatedBounds(by: angle) }
}

/// Lays out and draws text boxes with Core Text.
public enum TextRenderer {
  /// The font of a box, with its bold face when asked and available.
  public static func font(of box: TextBox) -> CTFont {
    var font = CTFontCreateWithName(box.fontName as CFString, box.size, nil)
    if box.isBold,
      let bold = CTFontCreateCopyWithSymbolicTraits(font, box.size, nil, .boldTrait, .boldTrait)
    {
      font = bold
    }
    if box.isItalic,
      let italic = CTFontCreateCopyWithSymbolicTraits(
        font, box.size, nil, .italicTrait, .italicTrait)
    {
      font = italic
    }
    return font
  }

  private static func attributed(_ box: TextBox) -> CFAttributedString {
    var alignment: CTTextAlignment =
      switch box.alignment {
      case .left: .left
      case .center: .center
      case .right: .right
      case .justified: .justified
      }
    let style = withUnsafeMutablePointer(to: &alignment) { pointer in
      let setting = CTParagraphStyleSetting(
        spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pointer)
      return CTParagraphStyleCreate([setting], 1)
    }
    let c = box.color.count == 4 ? box.color : [0, 0, 0, 1]
    let attributes: [CFString: Any] = [
      kCTFontAttributeName: font(of: box),
      kCTForegroundColorAttributeName: CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: c[3]),
      kCTParagraphStyleAttributeName: style,
    ]
    // An empty box still has the height of one line, so it can be seen and clicked.
    let text = box.text.isEmpty ? " " : box.text
    return CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)
  }

  /// The height the box's text needs when wrapped in its width.
  public static func height(of box: TextBox) -> Double {
    let setter = CTFramesetterCreateWithAttributedString(attributed(box))
    let size = CTFramesetterSuggestFrameSizeWithConstraints(
      setter, CFRange(location: 0, length: 0), nil,
      CGSize(width: box.width, height: .greatestFiniteMagnitude), nil)
    return size.height.rounded(.up)
  }

  /// One laid-out line of a box: its text and where its baseline starts, measured from the
  /// box's top-left corner downward.
  public struct Line: Hashable, Sendable {
    /// The line's text, without the line break.
    public let text: String
    /// The horizontal offset of the line's start from the box's left edge.
    public let x: Double
    /// The vertical offset of the baseline from the box's top edge.
    public let baseline: Double
  }

  /// The lines of a box as wrapped in its width, for writers that cannot use Core Text, such as
  /// SVG.
  ///
  /// - Parameter box: The box.
  /// - Returns: The lines from top to bottom; empty for an empty box.
  public static func lines(of box: TextBox) -> [Line] {
    guard !box.text.isEmpty else { return [] }
    let height = Self.height(of: box)
    let setter = CTFramesetterCreateWithAttributedString(attributed(box))
    let path = CGPath(rect: CGRect(x: 0, y: 0, width: box.width, height: height), transform: nil)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil)
    let lines = CTFrameGetLines(frame) as? [CTLine] ?? []
    var origins = [CGPoint](repeating: .zero, count: lines.count)
    CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
    let text = box.text as NSString
    return zip(lines, origins).map { line, origin in
      let range = CTLineGetStringRange(line)
      let content = text.substring(with: NSRange(location: range.location, length: range.length))
      return Line(
        text: content.trimmingCharacters(in: .newlines), x: origin.x,
        baseline: height - origin.y)
    }
  }

  /// Draws text boxes. In a PDF context the text stays text: selectable and searchable.
  ///
  /// - Parameters:
  ///   - boxes: The boxes to draw.
  ///   - context: The context to draw into, with the page's top-left orientation.
  public static func draw(_ boxes: [TextBox], in context: CGContext) {
    for box in boxes where !box.text.isEmpty {
      let rect = box.bounds
      context.saveGState()
      context.rotate(around: CGPoint(x: rect.midX, y: rect.midY), by: box.angle)
      // Core Text draws upward from the baseline; the page's context points down.
      context.translateBy(x: rect.minX, y: rect.maxY)
      context.scaleBy(x: 1, y: -1)
      let setter = CTFramesetterCreateWithAttributedString(attributed(box))
      let path = CGPath(
        rect: CGRect(x: 0, y: 0, width: rect.width, height: rect.height), transform: nil)
      CTFrameDraw(
        CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil), context)
      context.restoreGState()
    }
  }
}

extension CGRect {
  /// The smallest upright rectangle holding this one once turned around its center.
  ///
  /// - Parameter angle: The rotation in radians.
  /// - Returns: This rectangle itself when the angle is zero.
  public func rotatedBounds(by angle: Double) -> CGRect {
    guard angle != 0 else { return self }
    let c = abs(cos(angle)), s = abs(sin(angle))
    let w = width * c + height * s
    let h = width * s + height * c
    return CGRect(x: midX - w / 2, y: midY - h / 2, width: w, height: h)
  }
}

extension CGContext {
  /// Turns the drawing around a point, clockwise on a top-left page.
  func rotate(around center: CGPoint, by angle: Double) {
    guard angle != 0 else { return }
    translateBy(x: center.x, y: center.y)
    rotate(by: angle)
    translateBy(x: -center.x, y: -center.y)
  }
}
