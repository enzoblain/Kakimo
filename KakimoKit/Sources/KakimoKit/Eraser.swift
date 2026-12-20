/// The eraser tool: removes ink under a round tip, either whole strokes or only the part touched.
///
/// The eraser acts on a stroke's recorded centerline, not on its rendered width, so the result
/// does not depend on the pen that drew it. Like Xournal++'s two erasers, the whole-stroke
/// eraser deletes any stroke the tip touches, and the partial one cuts the touched part out and
/// keeps the rest as separate strokes.
public struct Eraser: Hashable, Sendable {
  /// How much of a touched stroke is removed.
  public enum Mode: Hashable, Sendable {
    /// Only the part of the stroke under the tip; the rest is kept, split into new strokes.
    case partial
    /// The whole stroke, as soon as the tip touches it.
    case stroke
  }

  /// How much of a touched stroke is removed.
  public var mode: Mode
  /// The radius of the tip, in points.
  public var radius: Double

  /// Creates an eraser.
  ///
  /// - Parameters:
  ///   - mode: How much of a touched stroke is removed. Defaults to ``Mode/partial``.
  ///   - radius: The tip radius in points; negative values become 0. Defaults to 4.
  public init(mode: Mode = .partial, radius: Double = 4) {
    self.mode = mode
    self.radius = max(radius.isNaN ? 0 : radius, 0)
  }

  /// Erases along a straight move of the tip.
  ///
  /// Input events are sparse: a fast move jumps over strokes between two events, so the tip is
  /// treated as sweeping the whole segment from the previous position to the new one.
  ///
  /// - Parameters:
  ///   - strokes: The strokes of the page, in drawing order.
  ///   - from: The tip's previous position as `(x, y)` in page points; equal to `to` for a
  ///     press without move.
  ///   - to: The tip's new position as `(x, y)` in page points.
  /// - Returns: The strokes left, in the same order. A split stroke is replaced in place by its
  ///   remaining pieces, in drawing order. Strokes the tip does not touch are returned as is.
  public func erase(
    _ strokes: [Stroke], from: (x: Double, y: Double), to: (x: Double, y: Double)
  ) -> [Stroke] {
    let sweep = Sweep(from: from, to: to, radius: radius)
    var result: [Stroke] = []
    result.reserveCapacity(strokes.count)
    for stroke in strokes {
      switch mode {
      case .stroke:
        if !sweep.touches(stroke) { result.append(stroke) }
      case .partial:
        result.append(contentsOf: sweep.cut(stroke))
      }
    }
    return result
  }
}

/// The area swept by the eraser tip: a capsule, the points within `radius` of a segment.
private struct Sweep {
  let ax: Double
  let ay: Double
  let bx: Double
  let by: Double
  let radius: Double

  init(from: (x: Double, y: Double), to: (x: Double, y: Double), radius: Double) {
    ax = from.x
    ay = from.y
    bx = to.x
    by = to.y
    self.radius = radius
  }

  /// Whether any part of the stroke lies in the capsule.
  func touches(_ stroke: Stroke) -> Bool {
    let points = stroke.points
    if points.count == 1 { return contains(points[0]) }
    for index in points.indices.dropLast()
    where covered(from: points[index], to: points[index + 1]) != nil {
      return true
    }
    return false
  }

  /// Cuts the covered parts out of a stroke.
  ///
  /// - Returns: The pieces left, in drawing order; empty if nothing is left. A piece reduced to
  ///   one point is dropped, as it would be an invisible dot.
  func cut(_ stroke: Stroke) -> [Stroke] {
    let points = stroke.points
    if points.count < 2 {
      return touches(stroke) ? [] : [stroke]
    }
    var pieces: [[StrokePoint]] = []
    var current: [StrokePoint] = []
    var touched = false
    for index in points.indices.dropLast() {
      let start = points[index]
      let end = points[index + 1]
      guard let span = covered(from: start, to: end) else {
        if current.isEmpty { current = [start] }
        current.append(end)
        continue
      }
      touched = true
      if span.lowerBound > 0 {
        if current.isEmpty { current = [start] }
        current.append(Self.interpolate(start, end, span.lowerBound))
      }
      pieces.append(current)
      current = []
      if span.upperBound < 1 {
        current = [Self.interpolate(start, end, span.upperBound), end]
      }
    }
    pieces.append(current)
    guard touched else { return [stroke] }
    return pieces.map { Stroke(points: $0, pen: stroke.pen, isPolyline: stroke.isPolyline) }.filter
    { $0.points.count >= 2 }
  }

  private func contains(_ point: StrokePoint) -> Bool {
    let dx = bx - ax
    let dy = by - ay
    let lengthSquared = dx * dx + dy * dy
    var t = 0.0
    if lengthSquared > 0 {
      t = min(max(((point.x - ax) * dx + (point.y - ay) * dy) / lengthSquared, 0), 1)
    }
    let px = ax + t * dx - point.x
    let py = ay + t * dy - point.y
    return px * px + py * py <= radius * radius
  }

  /// The part of the segment `start`–`end` inside the capsule, as a range of its parameter
  /// from 0 (at `start`) to 1 (at `end`), or `nil` if it stays outside.
  ///
  /// The capsule is convex, so the part is one range: the union of what lies in each of its
  /// three convex pieces (a rectangle along the sweep and a disc at each end), which overlap.
  private func covered(from start: StrokePoint, to end: StrokePoint) -> ClosedRange<Double>? {
    let spans = [
      disc(start, end, centerX: ax, centerY: ay),
      disc(start, end, centerX: bx, centerY: by),
      rectangle(start, end),
    ].compactMap { $0 }
    guard let low = spans.map(\.lowerBound).min(), let high = spans.map(\.upperBound).max()
    else { return nil }
    return low...high
  }

  private func disc(
    _ start: StrokePoint, _ end: StrokePoint, centerX: Double, centerY: Double
  ) -> ClosedRange<Double>? {
    let dx = end.x - start.x
    let dy = end.y - start.y
    let fx = start.x - centerX
    let fy = start.y - centerY
    let a = dx * dx + dy * dy
    let b = 2 * (fx * dx + fy * dy)
    let c = fx * fx + fy * fy - radius * radius
    let discriminant = b * b - 4 * a * c
    guard a > 0, discriminant >= 0 else { return nil }
    let root = discriminant.squareRoot()
    return clipped((-b - root) / (2 * a), (-b + root) / (2 * a))
  }

  /// The part inside the rectangle of the capsule, found in a frame where the sweep lies along
  /// the first axis, by clipping against its four sides.
  private func rectangle(_ start: StrokePoint, _ end: StrokePoint) -> ClosedRange<Double>? {
    let sx = bx - ax
    let sy = by - ay
    let length = (sx * sx + sy * sy).squareRoot()
    guard length > 0 else { return nil }
    let ux = sx / length
    let uy = sy / length
    let startAlong = (start.x - ax) * ux + (start.y - ay) * uy
    let startAcross = -(start.x - ax) * uy + (start.y - ay) * ux
    let moveAlong = (end.x - start.x) * ux + (end.y - start.y) * uy
    let moveAcross = -(end.x - start.x) * uy + (end.y - start.y) * ux
    var low = 0.0
    var high = 1.0
    for (origin, move, bounds) in [
      (startAlong, moveAlong, 0...length), (startAcross, moveAcross, -radius...radius),
    ] {
      if move == 0 {
        if !bounds.contains(origin) { return nil }
        continue
      }
      let t1 = (bounds.lowerBound - origin) / move
      let t2 = (bounds.upperBound - origin) / move
      low = max(low, min(t1, t2))
      high = min(high, max(t1, t2))
    }
    return low <= high ? low...high : nil
  }

  private func clipped(_ low: Double, _ high: Double) -> ClosedRange<Double>? {
    let low = max(low, 0)
    let high = min(high, 1)
    return low <= high ? low...high : nil
  }

  /// The point at `t` between two points, with pressure, tilt and time interpolated too.
  private static func interpolate(_ a: StrokePoint, _ b: StrokePoint, _ t: Double)
    -> StrokePoint
  {
    func mix(_ p: Double, _ q: Double) -> Double { p + (q - p) * t }
    return StrokePoint(
      x: mix(a.x, b.x), y: mix(a.y, b.y), pressure: mix(a.pressure, b.pressure),
      tiltX: mix(a.tiltX, b.tiltX), tiltY: mix(a.tiltY, b.tiltY), time: mix(a.time, b.time))
  }
}
