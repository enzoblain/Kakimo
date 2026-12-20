import Foundation

/// A right-angled set square laid on the page: strokes drawn along one of its edges come out
/// straight.
///
/// The square is a right isosceles triangle. Its right-angle corner is `origin`; the first leg
/// runs from there at `angle` (radians, y pointing down like the page), the second leg a
/// quarter turn clockwise on screen from the first.
public struct SetSquare: Hashable, Sendable {
  /// One side of the triangle.
  public struct Edge: Hashable, Sendable {
    /// Where the edge starts, in page points.
    public var start: (x: Double, y: Double)
    /// Where the edge ends, in page points.
    public var end: (x: Double, y: Double)

    /// Whether two values describe the same geometry.
    public static func == (lhs: Edge, rhs: Edge) -> Bool {
      lhs.start == rhs.start && lhs.end == rhs.end
    }

    /// Hashes the geometry.
    public func hash(into hasher: inout Hasher) {
      hasher.combine(start.x)
      hasher.combine(start.y)
      hasher.combine(end.x)
      hasher.combine(end.y)
    }

    /// The point of the edge closest to `point`, never past either end.
    public func closestPoint(to point: (x: Double, y: Double)) -> (x: Double, y: Double) {
      let dx = end.x - start.x
      let dy = end.y - start.y
      let squared = dx * dx + dy * dy
      guard squared > 0 else { return start }
      let t = min(max(((point.x - start.x) * dx + (point.y - start.y) * dy) / squared, 0), 1)
      return (start.x + t * dx, start.y + t * dy)
    }

    /// The distance from `point` to the edge.
    public func distance(to point: (x: Double, y: Double)) -> Double {
      let closest = closestPoint(to: point)
      return
        ((point.x - closest.x) * (point.x - closest.x)
        + (point.y - closest.y) * (point.y - closest.y)).squareRoot()
    }
  }

  /// The right-angle corner, in page points.
  public var origin: (x: Double, y: Double)
  /// The direction of the first leg, in radians.
  public var angle: Double
  /// The length of each leg, in points.
  public var legLength: Double

  /// Creates a set square.
  public init(origin: (x: Double, y: Double), angle: Double = 0, legLength: Double = 240) {
    self.origin = origin
    self.angle = angle
    self.legLength = legLength
  }

  /// Whether two values describe the same geometry.
  public static func == (lhs: SetSquare, rhs: SetSquare) -> Bool {
    lhs.origin == rhs.origin && lhs.angle == rhs.angle && lhs.legLength == rhs.legLength
  }

  /// Hashes the geometry.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(origin.x)
    hasher.combine(origin.y)
    hasher.combine(angle)
    hasher.combine(legLength)
  }

  /// The three corners: the right angle, then the ends of the first and second leg.
  public var vertices: [(x: Double, y: Double)] {
    let first = (origin.x + legLength * cos(angle), origin.y + legLength * sin(angle))
    let second = (
      origin.x + legLength * cos(angle + .pi / 2), origin.y + legLength * sin(angle + .pi / 2)
    )
    return [origin, first, second]
  }

  /// The three sides: both legs and the hypotenuse.
  public var edges: [Edge] {
    let corners = vertices
    return [
      Edge(start: corners[0], end: corners[1]),
      Edge(start: corners[0], end: corners[2]),
      Edge(start: corners[1], end: corners[2]),
    ]
  }

  /// Whether a point lies on the square's surface.
  public func contains(_ point: (x: Double, y: Double)) -> Bool {
    // In the legs' frame the surface is u >= 0, v >= 0, u + v <= legLength.
    let dx = point.x - origin.x
    let dy = point.y - origin.y
    let u = dx * cos(angle) + dy * sin(angle)
    let v = dx * cos(angle + .pi / 2) + dy * sin(angle + .pi / 2)
    return u >= 0 && v >= 0 && u + v <= legLength
  }

  /// The edge closest to `point` within `tolerance`, or `nil` if none is that near.
  public func nearestEdge(to point: (x: Double, y: Double), tolerance: Double) -> Edge? {
    edges
      .map { ($0, $0.distance(to: point)) }
      .filter { $0.1 <= tolerance }
      .min { $0.1 < $1.1 }?.0
  }

  /// A copy turned around the right-angle corner.
  ///
  /// - Parameters:
  ///   - angle: The new direction of the first leg, in radians.
  ///   - snapped: Whether to round it to the nearest 15°.
  /// - Returns: The turned square.
  public func rotated(to angle: Double, snapped: Bool = false) -> SetSquare {
    var copy = self
    copy.angle = snapped ? Snapping.snapAngle(angle) : angle
    return copy
  }

  /// A copy moved by an offset.
  public func moved(byX dx: Double, y dy: Double) -> SetSquare {
    var copy = self
    copy.origin = (origin.x + dx, origin.y + dy)
    return copy
  }

  /// A straight stroke along an edge between the projections of two points.
  ///
  /// - Parameters:
  ///   - edge: The edge to draw along.
  ///   - start: Where the pen went down; it is projected onto the edge.
  ///   - end: Where the pen is now; it is projected onto the edge.
  ///   - pen: The style of the stroke.
  /// - Returns: The stroke, or `nil` while both projections coincide.
  public static func stroke(
    along edge: Edge, from start: StrokePoint, to end: StrokePoint, pen: Pen = .standard
  ) -> Stroke? {
    var a = start
    var b = end
    (a.x, a.y) = edge.closestPoint(to: (start.x, start.y))
    (b.x, b.y) = edge.closestPoint(to: (end.x, end.y))
    return ShapeBuilder.stroke(.line, from: a, to: b, pen: pen)
  }
}
