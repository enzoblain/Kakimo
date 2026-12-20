/// The laser pointer's look: one of two variants, each with its own color, one of five sizes
/// and how long the trail takes to fade.
public struct LaserSettings: Codable, Equatable, Sendable {
  /// What the trail looks like.
  public enum Variant: String, CaseIterable, Codable, Sendable {
    /// A bright dot with a thin trail, like a pen.
    case pen
    /// A wide translucent trail, like a highlighter.
    case highlighter
  }

  /// The dot radii of the five sizes, in points, smallest first, for each variant.
  public static let radii: [Variant: [Double]] = [
    .pen: [2, 3.5, 5, 8, 12],
    .highlighter: [6, 9, 13, 18, 26],
  ]

  /// The slowest and fastest fade, in seconds.
  public static let fadeRange: ClosedRange<Double> = 0.1...3

  /// The variant in use.
  public var variant: Variant
  /// The pen variant's color as red, green, blue and alpha.
  public var penColor: [Double]
  /// The highlighter variant's color as red, green, blue and alpha.
  public var highlighterColor: [Double]
  /// The index of the size, from 0 to 4, for each variant.
  public var sizeIndex: [Variant: Int]
  /// How long the trail takes to fade out, in seconds. Xournal++ fades after 500 ms.
  public var fadeDuration: Double

  /// Creates settings; the defaults are a red pen of medium size fading in half a second.
  public init(
    variant: Variant = .pen, penColor: [Double] = [1, 0.1, 0.1, 1],
    highlighterColor: [Double] = [1, 0.85, 0, 0.5], sizeIndex: [Variant: Int] = [:],
    fadeDuration: Double = 0.5
  ) {
    precondition(penColor.count == 4 && highlighterColor.count == 4)
    self.variant = variant
    self.penColor = penColor
    self.highlighterColor = highlighterColor
    self.sizeIndex = sizeIndex
    self.fadeDuration = min(max(fadeDuration, Self.fadeRange.lowerBound), Self.fadeRange.upperBound)
  }

  /// The laser pointer these settings describe.
  public func makePointer() -> LaserPointer {
    let index = min(max(sizeIndex[variant] ?? 2, 0), 4)
    return LaserPointer(
      color: variant == .pen ? penColor : highlighterColor,
      radius: Self.radii[variant]?[index] ?? 5, fadeDuration: fadeDuration)
  }
}
