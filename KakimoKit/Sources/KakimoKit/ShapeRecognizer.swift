import Foundation

/// Turns a rough freehand stroke into the clean shape it was meant to be.
///
/// This is what the "shape recognition" pen mode does when the pen lifts: a wobbly line
/// becomes a straight one, a wobbly closed loop a rectangle or an ellipse. It recognizes
/// only what the shape tools can draw without a second anchor: lines, rectangles and
/// ellipses. Anything else is left as drawn.
public enum ShapeRecognizer {
  /// Points the stroke is resampled to, so that the fit does not depend on how fast the
  /// pen moved.
  static let sampleCount = 64
  /// Shorter strokes are taps and scribbles, not shapes; in points.
  static let minimumExtent = 12.0
  /// A line fit may deviate this share of the stroke's length from the straight chord.
  static let lineTolerance = 0.06
  /// A loop is closed when its ends are at most this share of its path length apart.
  static let closureTolerance = 0.2
  /// A closed loop fits a shape when its mean distance to the outline is at most this share
  /// of the loop's diagonal.
  static let outlineTolerance = 0.06

  /// Recognizes the shape a stroke was meant to be.
  ///
  /// - Parameter stroke: The freehand stroke, as the pen drew it.
  /// - Returns: The shape and a new stroke with the same pen and times, or `nil` if the
  ///   stroke is not close enough to any shape.
  public static func recognize(_ stroke: Stroke) -> (shape: ShapeKind, stroke: Stroke)? {
    guard let first = stroke.points.first, let last = stroke.points.last,
      let bounds = stroke.bounds
    else { return nil }
    let diagonal = (bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
    guard diagonal >= minimumExtent else { return nil }
    let samples = resample(stroke.points)
    let length = pathLength(samples)
    guard length > 0 else { return nil }

    let chord = distance((first.x, first.y), (last.x, last.y))
    if chord > (1 - closureTolerance) * length {
      let worst = samples.map { distanceToLine($0, (first.x, first.y), (last.x, last.y)) }.max()
      guard let worst, worst <= lineTolerance * chord else { return nil }
      return build(.line, from: first, to: last, stroke: stroke)
    }

    guard chord <= closureTolerance * length else { return nil }
    let center = (x: (bounds.minX + bounds.maxX) / 2, y: (bounds.minY + bounds.maxY) / 2)
    let rx = bounds.width / 2
    let ry = bounds.height / 2
    guard rx > 0, ry > 0 else { return nil }
    let rectangleError = meanError(samples) { point in
      min(
        abs(point.x - bounds.minX), abs(point.x - bounds.maxX),
        abs(point.y - bounds.minY), abs(point.y - bounds.maxY)
      )
    }
    let ellipseError = meanError(samples) { point in
      // Radial distance in the ellipse's own scale, brought back to points at the mean radius.
      let ratio =
        (((point.x - center.x) / rx) * ((point.x - center.x) / rx)
        + ((point.y - center.y) / ry) * ((point.y - center.y) / ry)).squareRoot()
      return abs(ratio - 1) * (rx + ry) / 2
    }
    let best = min(rectangleError, ellipseError)
    guard best <= outlineTolerance * diagonal else { return nil }
    let corner = (
      StrokePoint(x: bounds.minX, y: bounds.minY, time: first.time),
      StrokePoint(x: bounds.maxX, y: bounds.maxY, time: last.time)
    )
    let shape: ShapeKind = rectangleError < ellipseError ? .rectangle : .ellipse
    return build(shape, from: corner.0, to: corner.1, stroke: stroke)
  }

  private static func build(
    _ shape: ShapeKind, from start: StrokePoint, to end: StrokePoint, stroke: Stroke
  ) -> (shape: ShapeKind, stroke: Stroke)? {
    ShapeBuilder.stroke(shape, from: start, to: end, pen: stroke.pen).map { (shape, $0) }
  }

  private static func meanError(
    _ points: [(x: Double, y: Double)], _ error: ((x: Double, y: Double)) -> Double
  ) -> Double {
    points.map(error).reduce(0, +) / Double(points.count)
  }

  private static func distance(
    _ a: (x: Double, y: Double), _ b: (x: Double, y: Double)
  ) -> Double {
    ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
  }

  private static func distanceToLine(
    _ p: (x: Double, y: Double), _ a: (x: Double, y: Double), _ b: (x: Double, y: Double)
  ) -> Double {
    let length = distance(a, b)
    guard length > 0 else { return distance(p, a) }
    return abs((b.x - a.x) * (a.y - p.y) - (a.x - p.x) * (b.y - a.y)) / length
  }

  private static func pathLength(_ points: [(x: Double, y: Double)]) -> Double {
    zip(points, points.dropFirst()).map { distance($0, $1) }.reduce(0, +)
  }

  /// Resamples a polyline to ``sampleCount`` points evenly spaced along its length.
  private static func resample(_ points: [StrokePoint]) -> [(x: Double, y: Double)] {
    let path = points.map { (x: $0.x, y: $0.y) }
    let total = pathLength(path)
    guard path.count > 1, total > 0 else { return path }
    let step = total / Double(sampleCount - 1)
    var result = [path[0]]
    var carried = 0.0
    var previous = path[0]
    for next in path.dropFirst() {
      var segment = distance(previous, next)
      while carried + segment >= step, segment > 0 {
        let t = (step - carried) / segment
        previous = (previous.x + (next.x - previous.x) * t, previous.y + (next.y - previous.y) * t)
        result.append(previous)
        segment = distance(previous, next)
        carried = 0
      }
      carried += segment
      previous = next
    }
    if result.count < sampleCount, let last = path.last { result.append(last) }
    return result
  }
}
