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
    var distinct: [StrokePoint] = []
    for point in controls where !(distinct.last?.hasSamePosition(as: point) ?? false) {
      distinct.append(point)
    }
    guard let first = distinct.first, let last = distinct.last, distinct.count >= 2 else {
      return nil
    }
    var vertices: [(x: Double, y: Double)] = [(first.x, first.y)]
    for index in 0..<(distinct.count - 1) {
      // Duplicating the end points makes the curve start and stop at the first and last one.
      let p0 = distinct[max(index - 1, 0)]
      let p1 = distinct[index]
      let p2 = distinct[index + 1]
      let p3 = distinct[min(index + 2, distinct.count - 1)]
      for step in 1...splineSamplesPerSpan {
        let t = Double(step) / Double(splineSamplesPerSpan)
        vertices.append(
          (
            catmullRom(p0.x, p1.x, p2.x, p3.x, t),
            catmullRom(p0.y, p1.y, p2.y, p3.y, t)
          ))
      }
    }
    return makeStroke(vertices, start: first, end: last, pen: pen)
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

  private static func catmullRom(
    _ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, _ t: Double
  ) -> Double {
    let t2 = t * t
    let t3 = t2 * t
    return 0.5
      * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
        + (3 * p1 - p0 - 3 * p2 + p3) * t3)
  }

  /// Turns vertices into a stroke, spreading the drag's duration over them so that times
  /// never decrease.
  private static func makeStroke(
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
