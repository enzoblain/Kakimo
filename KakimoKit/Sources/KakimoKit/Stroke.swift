/// A freehand stroke: the ordered points of one pen gesture, from touch-down to lift-off.
///
/// A stroke stores its raw input and the ``Pen`` that styles it, so the same points can be
/// redrawn when the style changes.
public struct Stroke: Hashable, Sendable, Codable {
  /// The style the stroke is drawn with: color, width, dashes, fill and kind.
  public var pen: Pen

  /// Whether the renderer joins the points with straight segments instead of smoothing a
  /// curve through them. Shapes set it: their vertices are corners, which smoothing would
  /// round and overshoot.
  public var isPolyline: Bool

  /// The points, in the order they were drawn. Their times never decrease.
  public private(set) var points: [StrokePoint]

  /// Creates a stroke from points, in drawing order.
  ///
  /// The points go through ``append(_:)``, so they get the same clean-up as live input.
  ///
  /// - Parameters:
  ///   - points: The points, in the order they were drawn.
  ///   - pen: The style of the stroke. Defaults to ``Pen/standard``.
  ///   - isPolyline: Whether to draw straight segments between the points. Defaults to `false`.
  public init(points: [StrokePoint] = [], pen: Pen = .standard, isPolyline: Bool = false) {
    self.pen = pen
    self.isPolyline = isPolyline
    self.points = []
    self.points.reserveCapacity(points.count)
    for point in points {
      append(point)
    }
  }

  /// Creates a stroke from points that are already clean, keeping them as they are.
  init(pen: Pen, isPolyline: Bool, rawPoints: [StrokePoint]) {
    self.pen = pen
    self.isPolyline = isPolyline
    self.points = rawPoints
  }

  private enum CodingKeys: String, CodingKey {
    case pen, points, isPolyline
  }

  /// Decodes a stroke; files saved before shapes existed have no `isPolyline` and decode as
  /// freehand.
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    pen = try container.decode(Pen.self, forKey: .pen)
    points = try container.decode([StrokePoint].self, forKey: .points)
    isPolyline = try container.decodeIfPresent(Bool.self, forKey: .isPolyline) ?? false
  }

  /// Whether the stroke has no point yet.
  public var isEmpty: Bool { points.isEmpty }

  /// The time between the first and the last point, in seconds.
  public var duration: Double {
    guard let first = points.first, let last = points.last else { return 0 }
    return last.time - first.time
  }

  /// The smallest rectangle containing every point, or `nil` for an empty stroke.
  ///
  /// It covers the points' centers only: the renderer adds half the stroke width.
  public var bounds: StrokeBounds? {
    guard let first = points.first else { return nil }
    var bounds = StrokeBounds(minX: first.x, minY: first.y, maxX: first.x, maxY: first.y)
    for point in points.dropFirst() {
      bounds.minX = min(bounds.minX, point.x)
      bounds.minY = min(bounds.minY, point.y)
      bounds.maxX = max(bounds.maxX, point.x)
      bounds.maxY = max(bounds.maxY, point.y)
    }
    return bounds
  }

  /// Adds a point at the end of the stroke.
  ///
  /// Two kinds of input are folded into the previous point rather than added:
  /// - A point at the same position as the last one. Pens report pressure and tilt changes
  ///   without moving, most of all just after touch-down; keeping each of them would stack
  ///   zero-length segments that a renderer cannot orient. The last point takes the new
  ///   pressure and tilt instead, so the stroke ends with the pressure actually applied.
  /// - An earlier time than the last point. Event timestamps can repeat or jitter; a point is
  ///   never older than the one before it, so speed computations stay non-negative.
  ///
  /// - Parameter point: The point to add.
  public mutating func append(_ point: StrokePoint) {
    guard let last = points.last else {
      points.append(point)
      return
    }
    if point.hasSamePosition(as: last) {
      points[points.count - 1].pressure = point.pressure
      points[points.count - 1].tiltX = point.tiltX
      points[points.count - 1].tiltY = point.tiltY
      return
    }
    var point = point
    point.time = max(point.time, last.time)
    points.append(point)
  }
}

/// An axis-aligned rectangle in page points, the extent of a stroke.
public struct StrokeBounds: Hashable, Sendable {
  /// The left edge.
  public var minX: Double
  /// The top edge.
  public var minY: Double
  /// The right edge.
  public var maxX: Double
  /// The bottom edge.
  public var maxY: Double

  /// Creates a rectangle from its edges.
  ///
  /// - Parameters:
  ///   - minX: The left edge.
  ///   - minY: The top edge.
  ///   - maxX: The right edge.
  ///   - maxY: The bottom edge.
  public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
    self.minX = minX
    self.minY = minY
    self.maxX = maxX
    self.maxY = maxY
  }

  /// The width, `maxX - minX`.
  public var width: Double { maxX - minX }
  /// The height, `maxY - minY`.
  public var height: Double { maxY - minY }
}
