/// The style of a stroke: how its points become ink.
///
/// Kept apart from the recorded input so that restyling a stroke never touches its points. Each
/// stroke carries its own pen, so one page can mix colors, dashes and highlighter strokes, and
/// the style is saved with the stroke.
public struct Pen: Hashable, Sendable, Codable {
  /// What the stroke is, which decides how it is composited on the page.
  public enum Kind: String, Hashable, Sendable, Codable {
    /// Ordinary ink, whose width follows pressure.
    case pen
    /// A wide, translucent marker of constant width that darkens what is under it, like
    /// ink on paper, instead of hiding it.
    case highlighter
    /// Opaque paper color of constant width that hides the ink under it (the "whiteout"
    /// eraser); see ``PageBackground/whiteoutColor(showsPDF:)``.
    case whiteout
  }

  /// How the line is broken up along its length.
  public enum Dash: String, Hashable, Sendable, Codable, CaseIterable {
    /// An unbroken line.
    case solid
    /// Short strokes with gaps.
    case dashed
    /// Round dots with gaps.
    case dotted
    /// Alternating dashes and dots.
    case dashDot

    /// The pattern as alternating drawn and skipped lengths, in line widths; `nil` if solid.
    ///
    /// A drawn length of 0 leaves one round dot, as the line's caps are round.
    var pattern: [Double]? {
      switch self {
      case .solid: nil
      case .dashed: [4, 3]
      case .dotted: [0, 2]
      case .dashDot: [4, 2, 0, 2]
      }
    }
  }

  /// What the stroke is. Defaults to ``Kind/pen``.
  public var kind: Kind
  /// The ink color, as red, green, blue and alpha components from 0 to 1.
  ///
  /// The alpha component is the stroke's opacity; see ``opacity``.
  public var color: [Double]
  /// The width of a stroke drawn at full pressure, in points.
  public var width: Double
  /// The share of ``width`` kept at zero pressure, from 0 to 1.
  ///
  /// Above zero so that a light touch still leaves a visible line instead of vanishing.
  public var minimumPressureWidth: Double
  /// How the line is broken up.
  public var dash: Dash
  /// The opacity of the color that fills the area enclosed by the stroke, from 0 (no fill) to
  /// 1. The area is the stroke's path closed by a straight line from its end to its start.
  public var fill: Double

  /// Creates a pen.
  ///
  /// - Parameters:
  ///   - kind: What the stroke is. Defaults to ``Kind/pen``.
  ///   - color: Red, green, blue and alpha components, each from 0 to 1. Defaults to black.
  ///   - width: The full-pressure width, in points. Defaults to 1.41, Xournal++'s medium pen.
  ///   - minimumPressureWidth: The share of the width kept at zero pressure. Defaults to 0.25.
  ///   - dash: How the line is broken up. Defaults to ``Dash/solid``.
  ///   - fill: The opacity of the fill, from 0 to 1. Defaults to 0, no fill.
  public init(
    kind: Kind = .pen, color: [Double] = [0, 0, 0, 1], width: Double = 1.41,
    minimumPressureWidth: Double = 0.25, dash: Dash = .solid, fill: Double = 0
  ) {
    precondition(color.count == 4, "A color has red, green, blue and alpha components")
    self.kind = kind
    self.color = color.map { Self.clamp($0) }
    self.width = max(width.isNaN ? 0 : width, 0)
    self.minimumPressureWidth = Self.clamp(minimumPressureWidth)
    self.dash = dash
    self.fill = Self.clamp(fill)
  }

  /// The pen a new document starts with, and the one the default tool selects: thin black ink.
  public static let standard = Pen()

  /// A marker: yellow, half transparent, 10 points wide whatever the pressure.
  public static let highlighter = Pen(
    kind: .highlighter, color: [1, 0.9, 0, 0.5], width: 10, minimumPressureWidth: 1)

  /// Paper-colored ink, 12 points wide whatever the pressure.
  public static let whiteout = Pen(
    kind: .whiteout, color: [1, 1, 1, 1], width: 12, minimumPressureWidth: 1)

  /// The opacity of the stroke, from 0 to 1: the alpha of ``color``.
  public var opacity: Double {
    get { color[3] }
    set { color[3] = Self.clamp(newValue) }
  }

  /// The color the stroke is drawn with: the pen's own, except for ``Kind/whiteout``, which
  /// paints the page's paper color so it hides what it covers.
  ///
  /// - Parameter whiteout: The color whiteout paints, from
  ///   ``PageBackground/whiteoutColor(showsPDF:)``.
  /// - Returns: Red, green, blue and alpha components.
  func renderedColor(whiteout: [Double]) -> [Double] {
    kind == .whiteout ? whiteout : color
  }

  /// The ink radius at a given pressure, in points.
  ///
  /// - Parameter pressure: The pressure, from 0 to 1.
  /// - Returns: Half the line width for that pressure.
  public func radius(atPressure pressure: Double) -> Double {
    let share = minimumPressureWidth + (1 - minimumPressureWidth) * pressure
    return width * share / 2
  }

  private static func clamp(_ value: Double) -> Double {
    min(max(value.isNaN ? 0 : value, 0), 1)
  }

  private enum CodingKeys: String, CodingKey {
    case kind, color, width, minimumPressureWidth, dash, fill
  }

  /// Decodes a pen, applying the same limits as ``init(kind:color:width:minimumPressureWidth:dash:fill:)``.
  ///
  /// Documents store pens in their own format (see `DocumentFormat`); this encoding carries
  /// strokes on the clipboard, whose data may come from anywhere, so it is checked the same way.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let color = try container.decode([Double].self, forKey: .color)
    guard color.count == 4 else {
      throw DecodingError.dataCorruptedError(
        forKey: .color, in: container,
        debugDescription: "A color has red, green, blue and alpha components")
    }
    self.init(
      kind: try container.decode(Kind.self, forKey: .kind),
      color: color,
      width: try container.decode(Double.self, forKey: .width),
      minimumPressureWidth: try container.decode(Double.self, forKey: .minimumPressureWidth),
      dash: try container.decode(Dash.self, forKey: .dash),
      fill: try container.decode(Double.self, forKey: .fill))
  }
}
