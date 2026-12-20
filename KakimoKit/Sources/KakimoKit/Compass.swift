import Foundation

/// A compass set on the page: a center and a radius, drawing circular arcs.
public struct Compass: Hashable, Sendable {
  /// The point the needle sits on, in page points.
  public var center: (x: Double, y: Double)
  /// The distance from the needle to the pencil, in points.
  public var radius: Double

  /// Number of segments per full turn of a drawn arc.
  static let segmentsPerTurn = 128

  /// Creates a compass.
  public init(center: (x: Double, y: Double), radius: Double) {
    self.center = center
    self.radius = radius
  }

  /// Whether two values describe the same geometry.
  public static func == (lhs: Compass, rhs: Compass) -> Bool {
    lhs.center == rhs.center && lhs.radius == rhs.radius
  }

  /// Hashes the geometry.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(center.x)
    hasher.combine(center.y)
    hasher.combine(radius)
  }

  /// The direction from the center to `point`, in radians in (-π, π].
  public func angle(of point: (x: Double, y: Double)) -> Double {
    atan2(point.y - center.y, point.x - center.x)
  }

  /// The point of the circle at an angle.
  public func point(at angle: Double) -> (x: Double, y: Double) {
    (center.x + radius * cos(angle), center.y + radius * sin(angle))
  }

  /// Whether `point` is within `tolerance` of the circle.
  public func isOnCircle(_ point: (x: Double, y: Double), tolerance: Double) -> Bool {
    let dx = point.x - center.x
    let dy = point.y - center.y
    return abs((dx * dx + dy * dy).squareRoot() - radius) <= tolerance
  }

  /// Follows an angle across the ±π seam: the angle equal to `angle` modulo a turn that is
  /// closest to `previous`, so a sweep can grow past half a turn.
  public static func unwrapped(_ angle: Double, after previous: Double) -> Double {
    var result = angle
    while result - previous > .pi { result -= 2 * .pi }
    while result - previous < -.pi { result += 2 * .pi }
    return result
  }

  /// The arc from one angle to another, drawn by the pencil.
  ///
  /// - Parameters:
  ///   - start: The angle where the pencil went down, in radians.
  ///   - end: The angle the pencil has reached, in radians; the sweep is `end - start`, so a
  ///     value beyond a turn draws more than a full circle and a smaller one runs backwards.
  ///   - duration: The time the drag took, in seconds, spread over the points.
  ///   - pen: The style of the stroke.
  /// - Returns: The stroke, or `nil` for a radius that is not positive or an empty sweep.
  public func arc(
    from start: Double, to end: Double, duration: Double = 0, pen: Pen = .standard
  ) -> Stroke? {
    let sweep = end - start
    guard radius > 0, sweep != 0 else { return nil }
    let segments = max(Int((abs(sweep) / (2 * .pi) * Double(Self.segmentsPerTurn)).rounded(.up)), 1)
    let vertices = (0...segments).map { step in
      point(at: start + sweep * Double(step) / Double(segments))
    }
    let first = StrokePoint(x: vertices[0].x, y: vertices[0].y)
    let last = StrokePoint(x: vertices[segments].x, y: vertices[segments].y, time: duration)
    return ShapeBuilder.makeStroke(vertices, start: first, end: last, pen: pen)
  }

  /// A straight stroke along the radius through `start`, from its distance to the center to
  /// the distance of `end` projected on that radius, as Xournal++'s compass draws radial lines.
  ///
  /// - Parameters:
  ///   - start: Where the pen went down; it fixes the radius's direction.
  ///   - end: Where the pen is now.
  ///   - pen: The style of the stroke.
  /// - Returns: The stroke, or `nil` when `start` is the center or both ends coincide.
  public func radialStroke(from start: StrokePoint, to end: StrokePoint, pen: Pen = .standard)
    -> Stroke?
  {
    let dx = start.x - center.x
    let dy = start.y - center.y
    let length = (dx * dx + dy * dy).squareRoot()
    guard length > 0 else { return nil }
    let unit = (x: dx / length, y: dy / length)
    let reach = max((end.x - center.x) * unit.x + (end.y - center.y) * unit.y, 0)
    var a = start
    var b = end
    (b.x, b.y) = (center.x + reach * unit.x, center.y + reach * unit.y)
    (a.x, a.y) = (center.x + length * unit.x, center.y + length * unit.y)
    return ShapeBuilder.stroke(.line, from: a, to: b, pen: pen)
  }

  /// A copy with its radius scaled, at least one point.
  public func scaled(by factor: Double) -> Compass {
    guard factor > 0 else { return self }
    return Compass(center: center, radius: max(radius * factor, 1))
  }
}
