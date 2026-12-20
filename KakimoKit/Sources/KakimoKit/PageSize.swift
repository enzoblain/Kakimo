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

extension PageSize {
  /// ISO 216 A5 portrait, 148 × 210 mm.
  public static let a5 = PageSize(widthInMillimetres: 148, heightInMillimetres: 210)
  /// ISO 216 A3 portrait, 297 × 420 mm.
  public static let a3 = PageSize(widthInMillimetres: 297, heightInMillimetres: 420)
  /// US Legal portrait, 8.5 × 14 inches.
  public static let legal = PageSize(width: 612, height: 1008)
  /// US Letter portrait, 8.5 × 11 inches.
  public static let letter = PageSize(width: 612, height: 792)
  /// The size turned a quarter turn: portrait becomes landscape and the reverse.
  public var rotated: PageSize { PageSize(width: height, height: width) }
}

extension PageSize {
  /// A unit the paper format dialog measures in.
  public enum Unit: String, CaseIterable, Sendable {
    case millimetres, centimetres, inches, points

    /// Points in one of the unit.
    public var pointsPerUnit: Double {
      switch self {
      case .millimetres: 72 / 25.4
      case .centimetres: 72 / 2.54
      case .inches: 72
      case .points: 1
      }
    }
  }

  /// The smallest and largest side a page may have, in points.
  public static let sideRange: ClosedRange<Double> = 36...14_400

  /// Creates a size from dimensions in a unit.
  ///
  /// - Parameters:
  ///   - width: The width, in `unit`.
  ///   - height: The height, in `unit`.
  ///   - unit: The unit both are given in.
  ///
  /// The initializer fails when a side is not a finite length within ``sideRange``.
  public init?(width: Double, height: Double, unit: Unit) {
    let w = width * unit.pointsPerUnit
    let h = height * unit.pointsPerUnit
    guard w.isFinite, h.isFinite, Self.sideRange.contains(w), Self.sideRange.contains(h) else {
      return nil
    }
    self.init(width: w, height: h)
  }
}
