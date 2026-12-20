import Foundation

/// What the shape recognizer turned a stroke into.
public enum RecognizedShape: Equatable, Sendable {
  /// A straight line, snapped to horizontal or vertical when nearly so.
  case line
  /// A rectangle with sides along the page's axes.
  case rectangle
  /// An ellipse with axes along the page's.
  case ellipse
  /// A triangle.
  case triangle
  /// A four-sided polygon that is not an axis-aligned rectangle.
  case quadrilateral
  /// A line with an arrowhead.
  case arrow
}

/// Turns a rough freehand stroke into the clean shape it was meant to be.
///
/// This is what the "shape recognition" pen mode does when the pen lifts, as in Xournal++: a
/// wobbly line becomes a straight one (horizontal or vertical when nearly so), a closed loop a
/// triangle, a rectangle, a quadrilateral or an ellipse. Like Xournal++ it also joins strokes:
/// lines drawn one after the other that close a triangle or a quadrilateral become that
/// polygon, and a line followed by a "V" at one of its ends becomes an arrow. Anything else is
/// left as drawn.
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
  /// A line within this angle of horizontal or vertical is made exactly so, in radians (5°).
  static let axisTolerance = 5 * Double.pi / 180
  /// Segments of separate strokes join when their ends are at most this share of the shorter
  /// one's length apart, with a floor of ``minimumJoin`` points.
  static let joinTolerance = 0.25
  /// The smallest join distance, in points.
  static let minimumJoin = 8.0
  /// How many earlier strokes a polygon or an arrow may be built from.
  public static let maximumJoinedStrokes = 3

  typealias Vertex = (x: Double, y: Double)

  /// Recognizes the shape a stroke was meant to be.
  ///
  /// - Parameters:
  ///   - stroke: The freehand stroke, as the pen drew it.
  ///   - gridSpacing: When set, the shape's corners and ends snap to a grid of this spacing.
  /// - Returns: The shape and a new stroke with the same pen and times, or `nil` if the
  ///   stroke is not close enough to any shape.
  public static func recognize(_ stroke: Stroke, gridSpacing: Double? = nil)
    -> (shape: RecognizedShape, stroke: Stroke)?
  {
    guard let fit = fit(stroke) else { return nil }
    return build(fit.shape, fit.vertices, stroke: stroke, gridSpacing: gridSpacing)
  }

  /// Recognizes a shape from a stroke and the strokes recognized just before it.
  ///
  /// Lines recognized one after the other that together close a triangle or a quadrilateral
  /// become that polygon, and a recognized line followed by a "V" drawn at one of its ends
  /// becomes an arrow; otherwise the stroke is recognized alone.
  ///
  /// - Parameters:
  ///   - stroke: The freehand stroke, as the pen drew it.
  ///   - previous: The strokes the recognizer produced before, oldest first, still on the page.
  ///   - gridSpacing: When set, the shape's corners and ends snap to a grid of this spacing.
  /// - Returns: The shape, its stroke and how many of the last `previous` strokes it replaces,
  ///   or `nil` if nothing is recognized.
  public static func recognize(
    _ stroke: Stroke, after previous: [Stroke], gridSpacing: Double? = nil
  ) -> (shape: RecognizedShape, stroke: Stroke, replacing: Int)? {
    let alone = fit(stroke)
    let own: [[Vertex]]
    if let alone, alone.shape == .line {
      own = [alone.vertices]
    } else if let open = openPolyline(stroke), open.count == 3 {
      own = [Array(open[0...1]), Array(open[1...2])]
    } else {
      own = []
    }
    if !own.isEmpty {
      for count in stride(from: 1, through: min(maximumJoinedStrokes, previous.count), by: 1) {
        let earlier = previous.suffix(count).map { $0.points.map { (x: $0.x, y: $0.y) } }
        guard earlier.allSatisfy({ $0.count == 2 }) else { break }
        if let polygon = closedPolygon(earlier + own),
          let built = build(
            polygon.count == 3 ? .triangle : .quadrilateral, polygon, stroke: stroke,
            gridSpacing: gridSpacing)
        {
          return (built.shape, built.stroke, count)
        }
        if count == 1, own.count == 2, let arrow = arrow(line: earlier[0], head: own),
          let built = build(.arrow, arrow, stroke: stroke, gridSpacing: gridSpacing)
        {
          return (built.shape, built.stroke, 1)
        }
      }
    }
    guard let alone else { return nil }
    return build(alone.shape, alone.vertices, stroke: stroke, gridSpacing: gridSpacing)
      .map { ($0.shape, $0.stroke, 0) }
  }

  /// The shape a single stroke fits and its defining points: a line's ends, a rectangle's or
  /// an ellipse's opposite corners, or a polygon's corners.
  static func fit(_ stroke: Stroke) -> (shape: RecognizedShape, vertices: [Vertex])? {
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
      return (.line, [(first.x, first.y), (last.x, last.y)])
    }

    guard chord <= closureTolerance * length else { return nil }
    let center = (x: (bounds.minX + bounds.maxX) / 2, y: (bounds.minY + bounds.maxY) / 2)
    let rx = bounds.width / 2
    let ry = bounds.height / 2
    guard rx > 0, ry > 0 else { return nil }
    let frame: [Vertex] = [(bounds.minX, bounds.minY), (bounds.maxX, bounds.maxY)]
    var candidates: [(shape: RecognizedShape, vertices: [Vertex], error: Double)] = [
      (
        .rectangle, frame,
        meanError(samples) { point in
          min(
            abs(point.x - bounds.minX), abs(point.x - bounds.maxX),
            abs(point.y - bounds.minY), abs(point.y - bounds.maxY))
        }
      ),
      (
        .ellipse, frame,
        meanError(samples) { point in
          // Radial distance in the ellipse's own scale, brought back to points at the mean
          // radius.
          let ratio =
            (((point.x - center.x) / rx) * ((point.x - center.x) / rx)
            + ((point.y - center.y) / ry) * ((point.y - center.y) / ry)).squareRoot()
          return abs(ratio - 1) * (rx + ry) / 2
        }
      ),
    ]
    let polygon = corners(ofLoop: samples, tolerance: lineTolerance * diagonal)
    if polygon.count == 3 || (polygon.count == 4 && !isAxisAligned(polygon)) {
      let closed = polygon + [polygon[0]]
      candidates.append(
        (
          polygon.count == 3 ? .triangle : .quadrilateral, polygon,
          meanError(samples) { point in
            zip(closed, closed.dropFirst()).map { distanceToSegment(point, $0, $1) }.min() ?? 0
          }
        ))
    }
    guard let best = candidates.min(by: { $0.error < $1.error }),
      best.error <= outlineTolerance * diagonal
    else { return nil }
    return (best.shape, best.vertices)
  }

  /// Builds the clean stroke of a shape from its defining points, snapped as asked.
  private static func build(
    _ shape: RecognizedShape, _ vertices: [Vertex], stroke: Stroke, gridSpacing: Double?
  ) -> (shape: RecognizedShape, stroke: Stroke)? {
    guard let first = stroke.points.first, let last = stroke.points.last else { return nil }
    var points = vertices
    if shape == .line { points = snappedToAxis(points) }
    if let gridSpacing {
      points = points.map {
        let snapped = Snapping.snapToGrid(StrokePoint(x: $0.x, y: $0.y), spacing: gridSpacing)
        return (snapped.x, snapped.y)
      }
    }
    let start = StrokePoint(x: points[0].x, y: points[0].y, time: first.time)
    let end = StrokePoint(
      x: points[points.count - 1].x, y: points[points.count - 1].y, time: last.time)
    let built: Stroke?
    switch shape {
    case .line: built = ShapeBuilder.stroke(.line, from: start, to: end, pen: stroke.pen)
    case .rectangle: built = ShapeBuilder.stroke(.rectangle, from: start, to: end, pen: stroke.pen)
    case .ellipse: built = ShapeBuilder.stroke(.ellipse, from: start, to: end, pen: stroke.pen)
    case .arrow: built = ShapeBuilder.stroke(.arrow, from: start, to: end, pen: stroke.pen)
    case .triangle, .quadrilateral:
      built = ShapeBuilder.makeStroke(
        points + [points[0]], start: start, end: start, pen: stroke.pen)
    }
    return built.map { (shape, $0) }
  }

  /// A line's ends with the second moved to make it exactly horizontal or vertical when it is
  /// within ``axisTolerance`` of that.
  private static func snappedToAxis(_ ends: [Vertex]) -> [Vertex] {
    guard ends.count == 2 else { return ends }
    let dx = ends[1].x - ends[0].x
    let dy = ends[1].y - ends[0].y
    let angle = abs(atan2(dy, dx))
    if angle <= axisTolerance || angle >= .pi - axisTolerance {
      return [ends[0], (ends[1].x, ends[0].y)]
    }
    if abs(angle - .pi / 2) <= axisTolerance { return [ends[0], (ends[0].x, ends[1].y)] }
    return ends
  }

  private static func isAxisAligned(_ polygon: [Vertex]) -> Bool {
    let closed = polygon + [polygon[0]]
    return zip(closed, closed.dropFirst()).allSatisfy { a, b in
      let angle = abs(atan2(b.y - a.y, b.x - a.x)).truncatingRemainder(dividingBy: .pi / 2)
      return min(angle, .pi / 2 - angle) <= 2 * axisTolerance
    }
  }

  /// The corners of a closed loop: its Douglas-Peucker simplification, without the points
  /// where it runs straight on (such as where the pen started mid-side).
  private static func corners(ofLoop samples: [Vertex], tolerance: Double) -> [Vertex] {
    var corners = simplify(samples, tolerance: tolerance)
    if corners.count > 1, let first = corners.first, let last = corners.last,
      distance(first, last) <= tolerance * 3
    {
      corners.removeLast()
    }
    var changed = true
    while changed, corners.count > 3 {
      changed = false
      for index in corners.indices {
        let previous = corners[(index + corners.count - 1) % corners.count]
        let next = corners[(index + 1) % corners.count]
        if distanceToSegment(corners[index], previous, next) <= tolerance {
          corners.remove(at: index)
          changed = true
          break
        }
      }
    }
    return corners
  }

  /// The corners of an open stroke drawn as straight segments, or `nil` if it is too small or
  /// not made of straight segments.
  private static func openPolyline(_ stroke: Stroke) -> [Vertex]? {
    guard let bounds = stroke.bounds else { return nil }
    let diagonal = (bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
    guard diagonal >= minimumExtent else { return nil }
    let samples = resample(stroke.points)
    return simplify(samples, tolerance: lineTolerance * diagonal)
  }

  /// Douglas-Peucker simplification of a polyline.
  private static func simplify(_ points: [Vertex], tolerance: Double) -> [Vertex] {
    guard points.count > 2, let first = points.first, let last = points.last else {
      return points
    }
    var farthest = 0
    var worst = -1.0
    for index in 1..<(points.count - 1) {
      let gap = distanceToSegment(points[index], first, last)
      if gap > worst {
        worst = gap
        farthest = index
      }
    }
    guard worst > tolerance else { return [first, last] }
    let head = simplify(Array(points[...farthest]), tolerance: tolerance)
    let tail = simplify(Array(points[farthest...]), tolerance: tolerance)
    return head + tail.dropFirst()
  }

  /// The corners of the closed polygon that segments of separate strokes make when chained
  /// end to end, each possibly drawn backwards; `nil` unless they close 3 or 4 sides.
  private static func closedPolygon(_ segments: [[Vertex]]) -> [Vertex]? {
    guard segments.count == 3 || segments.count == 4 else { return nil }
    let shortest = segments.map { distance($0[0], $0[1]) }.min() ?? 0
    let reach = max(joinTolerance * shortest, minimumJoin)
    var remaining = Array(segments.dropFirst())
    var chain = segments[0]
    while !remaining.isEmpty {
      guard let tip = chain.last,
        let index = remaining.firstIndex(where: {
          distance($0[0], tip) <= reach || distance($0[1], tip) <= reach
        })
      else { return nil }
      let next = remaining.remove(at: index)
      chain.append(distance(next[0], tip) <= reach ? next[1] : next[0])
    }
    guard let start = chain.first, let end = chain.last, distance(start, end) <= reach else {
      return nil
    }
    // The chain came back to its start, which is listed once.
    chain.removeLast()
    return chain
  }

  /// The tail and tip of an arrow made of a line and a "V" whose point is at one end of it,
  /// or `nil` if the "V" is not an arrowhead there.
  private static func arrow(line: [Vertex], head: [[Vertex]]) -> [Vertex]? {
    let tip = head[0][1]
    let barbs = [head[0][0], head[1][1]]
    let length = distance(line[0], line[1])
    let reach = max(joinTolerance * length, minimumJoin)
    let ends =
      distance(line[1], tip) <= reach
      ? (tail: line[0], tip: line[1])
      : distance(line[0], tip) <= reach
        ? (tail: line[1], tip: line[0]) : nil
    guard let ends else { return nil }
    let back = atan2(ends.tail.y - ends.tip.y, ends.tail.x - ends.tip.x)
    for barb in barbs {
      guard distance(barb, tip) <= 0.6 * length else { return nil }
      var turn = abs(atan2(barb.y - tip.y, barb.x - tip.x) - back)
      if turn > .pi { turn = 2 * .pi - turn }
      guard turn >= Double.pi / 18, turn <= Double.pi / 2.5 else { return nil }
    }
    return [ends.tail, ends.tip]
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

  private static func distanceToSegment(_ p: Vertex, _ a: Vertex, _ b: Vertex) -> Double {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let squared = dx * dx + dy * dy
    guard squared > 0 else { return distance(p, a) }
    let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / squared, 0), 1)
    return distance(p, (a.x + t * dx, a.y + t * dy))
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
