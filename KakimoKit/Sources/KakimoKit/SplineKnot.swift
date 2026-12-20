import Foundation

/// A point a spline passes through, with the direction it passes in.
///
/// As in Xournal++, a click places a knot and dragging from it sets its tangent; the tangent
/// can then be turned and scaled from the keyboard.
public struct SplineKnot: Equatable, Sendable {
  /// Where the curve passes, in page points.
  public var point: StrokePoint
  /// The vector from the knot to its outgoing Bézier control point, or `nil` for the smooth
  /// Catmull-Rom direction through its neighbors.
  public var tangent: (x: Double, y: Double)?

  /// Creates a knot.
  public init(point: StrokePoint, tangent: (x: Double, y: Double)? = nil) {
    self.point = point
    self.tangent = tangent
  }

  /// Whether two knots have the same point and tangent.
  public static func == (lhs: SplineKnot, rhs: SplineKnot) -> Bool {
    lhs.point == rhs.point && lhs.tangent?.x == rhs.tangent?.x
      && lhs.tangent?.y == rhs.tangent?.y
  }

  /// A copy moved by an offset, tangent kept.
  public func moved(byX dx: Double, y dy: Double) -> SplineKnot {
    var copy = self
    copy.point.x += dx
    copy.point.y += dy
    return copy
  }

  /// A copy whose tangent is turned by an angle; a knot without a tangent is unchanged.
  ///
  /// - Parameter angle: The angle in radians, clockwise on the page (y points down).
  /// - Returns: The turned knot.
  public func turned(by angle: Double) -> SplineKnot {
    guard let tangent else { return self }
    var copy = self
    copy.tangent = (
      tangent.x * cos(angle) - tangent.y * sin(angle),
      tangent.x * sin(angle) + tangent.y * cos(angle)
    )
    return copy
  }

  /// A copy whose tangent is scaled; a knot without a tangent is unchanged.
  ///
  /// - Parameter factor: The scale, above 0.
  /// - Returns: The scaled knot.
  public func scaled(by factor: Double) -> SplineKnot {
    guard let tangent, factor > 0 else { return self }
    var copy = self
    copy.tangent = (tangent.x * factor, tangent.y * factor)
    return copy
  }
}
