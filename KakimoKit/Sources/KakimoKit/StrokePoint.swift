/// One sample of a stroke: where the pen was, how hard it pressed, how it leaned and when.
///
/// Values are normalized on creation so that every input device produces the same ranges:
/// a mouse reports full pressure and no tilt, a trackpad its click force, a tablet pen all of
/// them.
public struct StrokePoint: Hashable, Sendable, Codable {
  /// The horizontal position on the page, in points from its left edge.
  public var x: Double
  /// The vertical position on the page, in points from its top edge.
  public var y: Double
  /// The pressure, from 0 (touching without force) to 1 (full force).
  public var pressure: Double
  /// The pen's tilt along the page's horizontal axis, from -1 (flat, leaning left) to 1
  /// (flat, leaning right); 0 is upright.
  public var tiltX: Double
  /// The pen's tilt along the page's vertical axis, from -1 (flat, leaning up) to 1 (flat,
  /// leaning down); 0 is upright.
  public var tiltY: Double
  /// The time of the sample, in seconds since the stroke's first point.
  public var time: Double

  /// Creates a stroke point, clamping pressure and tilt to their ranges.
  ///
  /// Drivers sometimes report values slightly out of range, or not a number when a device
  /// lacks the sensor; those become the nearest valid value, and a missing pressure becomes
  /// full pressure so that the stroke keeps its nominal width.
  ///
  /// - Parameters:
  ///   - x: The horizontal position on the page, in points.
  ///   - y: The vertical position on the page, in points.
  ///   - pressure: The pressure, from 0 to 1. Defaults to full pressure.
  ///   - tiltX: The horizontal tilt, from -1 to 1. Defaults to upright.
  ///   - tiltY: The vertical tilt, from -1 to 1. Defaults to upright.
  ///   - time: Seconds since the stroke's first point. Defaults to 0.
  public init(
    x: Double, y: Double, pressure: Double = 1, tiltX: Double = 0, tiltY: Double = 0,
    time: Double = 0
  ) {
    self.x = x
    self.y = y
    self.pressure = Self.clamp(pressure, to: 0...1, ifNaN: 1)
    self.tiltX = Self.clamp(tiltX, to: -1...1, ifNaN: 0)
    self.tiltY = Self.clamp(tiltY, to: -1...1, ifNaN: 0)
    self.time = time.isNaN ? 0 : max(0, time)
  }

  /// Whether this point lies at the same position as another one, ignoring the other values.
  ///
  /// - Parameter other: The point to compare with.
  /// - Returns: `true` if both points have the same coordinates.
  public func hasSamePosition(as other: StrokePoint) -> Bool {
    x == other.x && y == other.y
  }

  private static func clamp(
    _ value: Double, to range: ClosedRange<Double>, ifNaN fallback: Double
  ) -> Double {
    value.isNaN ? fallback : min(max(value, range.lowerBound), range.upperBound)
  }
}
