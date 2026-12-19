/// The settings of the pen tool: how a stroke's points become ink.
///
/// Kept apart from ``Stroke`` so that changing the pen restyles strokes without touching their
/// recorded input.
public struct Pen: Hashable, Sendable {
  /// The ink color, as red, green, blue and alpha components from 0 to 1.
  public var color: [Double]
  /// The width of a stroke drawn at full pressure, in points.
  public var width: Double
  /// The share of ``width`` kept at zero pressure, from 0 to 1.
  ///
  /// Above zero so that a light touch still leaves a visible line instead of vanishing.
  public var minimumPressureWidth: Double

  /// Creates a pen.
  ///
  /// - Parameters:
  ///   - color: Red, green, blue and alpha components, each from 0 to 1. Defaults to black.
  ///   - width: The full-pressure width, in points. Defaults to 1.41, Xournal++'s medium pen.
  ///   - minimumPressureWidth: The share of the width kept at zero pressure. Defaults to 0.25.
  public init(
    color: [Double] = [0, 0, 0, 1], width: Double = 1.41, minimumPressureWidth: Double = 0.25
  ) {
    precondition(color.count == 4, "A color has red, green, blue and alpha components")
    self.color = color.map { min(max($0, 0), 1) }
    self.width = max(width, 0)
    self.minimumPressureWidth = min(max(minimumPressureWidth, 0), 1)
  }

  /// The ink radius at a given pressure, in points.
  ///
  /// - Parameter pressure: The pressure, from 0 to 1.
  /// - Returns: Half the line width for that pressure.
  public func radius(atPressure pressure: Double) -> Double {
    let share = minimumPressureWidth + (1 - minimumPressureWidth) * pressure
    return width * share / 2
  }
}
