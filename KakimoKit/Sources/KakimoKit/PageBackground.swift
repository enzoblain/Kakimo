/// The paper of a page: its color and the pattern printed on it.
///
/// Kept apart from the strokes so that changing the paper never touches the ink.
public struct PageBackground: Hashable, Sendable {
  /// The pattern printed on the paper.
  public enum Style: String, CaseIterable, Hashable, Sendable, Codable {
    /// Blank paper.
    case plain
    /// Horizontal lines.
    case ruled
    /// Horizontal lines with a vertical margin line on the left.
    case ruledWithMargin
    /// Horizontal and vertical lines forming squares.
    case grid
    /// A regular lattice of dots.
    case dots
    /// Vertical lines crossed by two families of diagonals at ±30° from the horizontal, which
    /// form the equilateral triangles of isometric drawing paper.
    case isometric
    /// Dots on the crossings of the isometric lattice: the corners of the same equilateral
    /// triangles, without the lines.
    case isometricDots
  }

  /// The pattern.
  public var style: Style
  /// The paper color, as red, green, blue and alpha components from 0 to 1.
  public var paperColor: [Double]
  /// The color of the lines and dots, as red, green, blue and alpha components from 0 to 1.
  public var lineColor: [Double]
  /// The distance between two lines or dots, in points.
  public var spacing: Double
  /// Whether the paper is hidden: the page then shows plain white, without its pattern and
  /// without the PDF page behind it, so the ink can be read or exported alone. It is the
  /// "Background" pseudo-layer's eye.
  public var isHidden: Bool

  /// White paper, as the page of a new document.
  public static let whitePaper = [1.0, 1.0, 1.0, 1.0]
  /// The default pattern color: a light blue-gray that stays behind the ink.
  public static let defaultLineColor = [0.62, 0.72, 0.84, 1.0]
  /// The default spacing, 7 mm, Xournal++'s ruled and grid spacing.
  public static let defaultSpacing = 7 * 72 / 25.4

  /// Creates a background.
  ///
  /// - Parameters:
  ///   - style: The pattern. Defaults to plain.
  ///   - paperColor: Red, green, blue and alpha components, each from 0 to 1. Defaults to white.
  ///   - lineColor: The pattern color, as four components. Defaults to light blue-gray.
  ///   - spacing: The distance between lines or dots, in points; at least 2.
  ///   - isHidden: Whether the paper is hidden. Defaults to shown.
  public init(
    style: Style = .plain, paperColor: [Double] = whitePaper,
    lineColor: [Double] = defaultLineColor, spacing: Double = defaultSpacing,
    isHidden: Bool = false
  ) {
    precondition(
      paperColor.count == 4 && lineColor.count == 4,
      "A color has red, green, blue and alpha components")
    self.style = style
    self.paperColor = paperColor.map { min(max($0, 0), 1) }
    self.lineColor = lineColor.map { min(max($0, 0), 1) }
    self.spacing = max(spacing, 2)
    self.isHidden = isHidden
  }

  /// The color whiteout strokes paint on this page: the paper as it shows, made opaque, so
  /// whiteout blends into colored paper instead of leaving white bands.
  ///
  /// A page showing a PDF is drawn on plain white paper under the PDF, so whiteout there is
  /// white and covers the PDF's content like correction tape.
  ///
  /// - Parameter showsPDF: Whether a PDF page is drawn as the paper instead of the pattern.
  /// - Returns: Red, green, blue and alpha components, alpha 1.
  public func whiteoutColor(showsPDF: Bool = false) -> [Double] {
    showsPDF || isHidden ? Self.whitePaper : [paperColor[0], paperColor[1], paperColor[2], 1]
  }

  /// Plain white paper.
  public static let plain = PageBackground()
}
