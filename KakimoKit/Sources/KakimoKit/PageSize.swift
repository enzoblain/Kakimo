/// The size of a page, in PostScript points (1/72 inch), the unit of PDF and Core Graphics.
public struct PageSize: Hashable, Sendable {
  /// Points in one millimetre.
  private static let pointsPerMillimetre = 72 / 25.4

  /// The page width, in points.
  public var width: Double
  /// The page height, in points.
  public var height: Double

  /// Creates a page size in points.
  ///
  /// - Parameters:
  ///   - width: The width, in points.
  ///   - height: The height, in points.
  public init(width: Double, height: Double) {
    self.width = width
    self.height = height
  }

  /// Creates a page size from dimensions in millimetres, as paper sizes are defined.
  ///
  /// - Parameters:
  ///   - widthInMillimetres: The width, in millimetres.
  ///   - heightInMillimetres: The height, in millimetres.
  public init(widthInMillimetres: Double, heightInMillimetres: Double) {
    self.init(
      width: widthInMillimetres * Self.pointsPerMillimetre,
      height: heightInMillimetres * Self.pointsPerMillimetre
    )
  }

  /// ISO 216 A4 portrait, 210 × 297 mm: the default size of a new page.
  public static let a4 = PageSize(widthInMillimetres: 210, heightInMillimetres: 297)
}
