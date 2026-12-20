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
    case left, center, right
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
  /// How the lines are aligned.
  public var alignment: Alignment
  /// The color, as red, green, blue and alpha in 0...1.
  public var color: [Double]
  /// The address the box opens when clicked, or `nil`. Kept as typed by the user after
  /// ``ObjectLink/normalized(_:)``.
  public var link: String?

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
    color: [Double] = [0, 0, 0, 1], link: String? = nil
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
  }

  /// The box's rectangle on the page, with the height the text needs.
  public var bounds: CGRect {
    CGRect(x: x, y: y, width: width, height: TextRenderer.height(of: self))
  }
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
    return font
  }

  private static func attributed(_ box: TextBox) -> CFAttributedString {
    var alignment: CTTextAlignment =
      switch box.alignment {
      case .left: .left
      case .center: .center
      case .right: .right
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

  /// Draws text boxes. In a PDF context the text stays text: selectable and searchable.
  ///
  /// - Parameters:
  ///   - boxes: The boxes to draw.
  ///   - context: The context to draw into, with the page's top-left orientation.
  public static func draw(_ boxes: [TextBox], in context: CGContext) {
    for box in boxes where !box.text.isEmpty {
      let rect = box.bounds
      context.saveGState()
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
