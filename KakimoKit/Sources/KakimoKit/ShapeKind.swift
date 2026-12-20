import Foundation

/// The geometric shapes the shape tools draw.
public enum ShapeKind: String, Hashable, Sendable, Codable, CaseIterable {
  /// A straight segment from the press point to the release point.
  case line
  /// An axis-aligned rectangle with the two points as opposite corners.
  case rectangle
  /// The ellipse inscribed in the rectangle of the two points.
  case ellipse
  /// A segment with an arrowhead at its end.
  case arrow
  /// A segment with an arrowhead at both ends.
  case doubleArrow
  /// Two perpendicular axes meeting at the bottom-left corner of the rectangle of the two
  /// points, each ending in an arrowhead.
  case axes
}

/// Builds the strokes of the shape tools.
///
/// A shape is stored as an ordinary ``Stroke`` whose points are the vertices of its outline
/// (or a dense sampling for curves), so the renderer, eraser, undo and the file format treat
/// it like any other ink and it stays a vector at every zoom. Points carry full pressure, so
/// the line has the pen's nominal width.
public enum ShapeBuilder {
  /// Number of segments used to approximate an ellipse; enough to look round at 400 % zoom.
  static let ellipseSegments = 96
  /// Samples per span between two control points of a spline.
  static let splineSamplesPerSpan = 16
  /// The arrowhead length as a share of the segment length, capped by ``maximumHeadLength``.
  static let headRatio = 0.2
  /// The arrowhead length cap, in points, so that long arrows keep a readable head.
  static let maximumHeadLength = 18.0
  /// The angle between an arrowhead barb and the shaft, in radians.
  static let headAngle = Double.pi / 7

  /// Builds a shape from the two points of a drag.
  ///
  /// - Parameters:
  ///   - shape: The shape to draw.
  ///   - start: Where the pen went down, in page points.
  ///   - end: Where the pen is now, in page points.
  ///   - pen: The style of the resulting stroke.
  /// - Returns: The stroke, or `nil` while both points coincide and nothing can be drawn.
  public static func stroke(
    _ shape: ShapeKind, from start: StrokePoint, to end: StrokePoint, pen: Pen = .standard
  ) -> Stroke? {
    guard !start.hasSamePosition(as: end) else { return nil }
    let a = (x: start.x, y: start.y)
    let b = (x: end.x, y: end.y)
    let vertices: [(x: Double, y: Double)]
    switch shape {
    case .line:
      vertices = [a, b]
    case .rectangle:
      vertices = [a, (b.x, a.y), b, (a.x, b.y), a]
    case .ellipse:
      let cx = (a.x + b.x) / 2
      let cy = (a.y + b.y) / 2
      let rx = abs(b.x - a.x) / 2
      let ry = abs(b.y - a.y) / 2
      vertices = (0...ellipseSegments).map { step in
        let angle = 2 * Double.pi * Double(step) / Double(ellipseSegments)
        return (cx + rx * cos(angle), cy + ry * sin(angle))
      }
    case .arrow:
      vertices = [a, b] + head(at: b, from: a)
    case .doubleArrow:
      vertices = head(at: a, from: b) + [a, b] + head(at: b, from: a)
    case .axes:
      let origin = (x: min(a.x, b.x), y: max(a.y, b.y))
      let top = (x: origin.x, y: min(a.y, b.y))
      let right = (x: max(a.x, b.x), y: origin.y)
      vertices =
        head(at: top, from: origin) + [top, origin, right]
        + head(at: right, from: origin)
    }
    return makeStroke(vertices, start: start, end: end, pen: pen)
  }

  /// Builds a smooth curve through control points, as the spline tool does.
  ///
  /// The curve is a Catmull-Rom spline: it passes through every control point, which is what
  /// users expect when they click where the curve must go.
  ///
  /// - Parameters:
  ///   - controls: The points to pass through, in order.
  ///   - pen: The style of the resulting stroke.
  /// - Returns: The stroke, or `nil` with fewer than two distinct control points.
  public static func spline(through controls: [StrokePoint], pen: Pen = .standard) -> Stroke? {
    spline(knots: controls.map { SplineKnot(point: $0) }, pen: pen)
  }

  /// Builds a spline through knots, each with an optional tangent.
  ///
  /// Each span between two knots is a cubic Bézier curve whose control points are the knots'
  /// tangent ends: `point + tangent` after a knot and `point - tangent` before the next. A knot
  /// without a tangent takes the Catmull-Rom one, a sixth of the vector from its previous to its
  /// next knot, which is the curve the points alone give.
  ///
  /// - Parameters:
  ///   - knots: The knots to pass through, in order.
  ///   - pen: The style of the resulting stroke.
  /// - Returns: The stroke, or `nil` with fewer than two distinct knots.
  public static func spline(knots: [SplineKnot], pen: Pen = .standard) -> Stroke? {
    var distinct: [SplineKnot] = []
    for knot in knots {
      if let last = distinct.last, last.point.hasSamePosition(as: knot.point) {
        // A tangent dragged from the same spot again replaces the earlier one.
        if knot.tangent != nil { distinct[distinct.count - 1].tangent = knot.tangent }
      } else {
        distinct.append(knot)
      }
    }
    guard let first = distinct.first?.point, let last = distinct.last?.point, distinct.count >= 2
    else { return nil }
    let tangents = distinct.indices.map { index -> (x: Double, y: Double) in
      if let tangent = distinct[index].tangent { return tangent }
      let previous = distinct[max(index - 1, 0)].point
      let next = distinct[min(index + 1, distinct.count - 1)].point
      return ((next.x - previous.x) / 6, (next.y - previous.y) / 6)
    }
    var vertices: [(x: Double, y: Double)] = [(first.x, first.y)]
    for index in 0..<(distinct.count - 1) {
      let p0 = distinct[index].point
      let p3 = distinct[index + 1].point
      let c1 = (x: p0.x + tangents[index].x, y: p0.y + tangents[index].y)
      let c2 = (x: p3.x - tangents[index + 1].x, y: p3.y - tangents[index + 1].y)
      for step in 1...splineSamplesPerSpan {
        let t = Double(step) / Double(splineSamplesPerSpan)
        vertices.append((bezier(p0.x, c1.x, c2.x, p3.x, t), bezier(p0.y, c1.y, c2.y, p3.y, t)))
      }
    }
    return makeStroke(vertices, start: first, end: last, pen: pen)
  }

  private static func bezier(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, _ t: Double)
    -> Double
  {
    let u = 1 - t
    return u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3
  }

  /// The corners a rectangle or ellipse drag spans, after its modifiers.
  ///
  /// - Parameters:
  ///   - anchor: Where the drag started.
  ///   - current: Where the pointer is now.
  ///   - square: Whether the shape is kept a square or a circle (Shift): the shorter side
  ///     grows to the longer one, towards the pointer.
  ///   - fromCenter: Whether the anchor is the shape's center instead of a corner (Option).
  /// - Returns: The two opposite corners to pass to ``stroke(_:from:to:pen:)``.
  public static func frame(
    from anchor: StrokePoint, to current: StrokePoint, square: Bool, fromCenter: Bool
  ) -> (start: StrokePoint, end: StrokePoint) {
    var dx = current.x - anchor.x
    var dy = current.y - anchor.y
    if square {
      let side = max(abs(dx), abs(dy))
      dx = dx < 0 ? -side : side
      dy = dy < 0 ? -side : side
    }
    var end = current
    end.x = anchor.x + dx
    end.y = anchor.y + dy
    guard fromCenter else { return (anchor, end) }
    var start = anchor
    start.x = anchor.x - dx
    start.y = anchor.y - dy
    return (start, end)
  }

  /// The two barbs of an arrowhead whose tip is `tip`, as the path tip → barb → tip → barb.
  private static func head(
    at tip: (x: Double, y: Double), from tail: (x: Double, y: Double)
  ) -> [(x: Double, y: Double)] {
    let dx = tail.x - tip.x
    let dy = tail.y - tip.y
    let length = (dx * dx + dy * dy).squareRoot()
    guard length > 0 else { return [] }
    let size = min(length * headRatio, maximumHeadLength)
    let base = atan2(dy, dx)
    func barb(_ angle: Double) -> (x: Double, y: Double) {
      (tip.x + size * cos(base + angle), tip.y + size * sin(base + angle))
    }
    return [barb(headAngle), tip, barb(-headAngle)]
  }

  /// Turns vertices into a stroke, spreading the drag's duration over them so that times
  /// never decrease.
  static func makeStroke(
    _ vertices: [(x: Double, y: Double)], start: StrokePoint, end: StrokePoint, pen: Pen
  ) -> Stroke {
    let count = max(vertices.count - 1, 1)
    let duration = max(end.time - start.time, 0)
    let points = vertices.enumerated().map { index, vertex in
      StrokePoint(
        x: vertex.x, y: vertex.y, time: start.time + duration * Double(index) / Double(count))
    }
    return Stroke(points: points, pen: pen, isPolyline: true)
  }
}
