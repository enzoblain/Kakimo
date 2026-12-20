import Foundation

/// Identifies one stroke of a page: the layer holding it and its position in that layer.
///
/// The position is only valid until the layers change; ``Page`` therefore clears its selection
/// on every edit.
public struct StrokeReference: Hashable, Sendable {
  /// The layer holding the stroke.
  public let layerID: Layer.ID
  /// The index of the stroke in the layer's drawing order.
  public let index: Int

  /// Creates a reference.
  ///
  /// - Parameters:
  ///   - layerID: The layer holding the stroke.
  ///   - index: The index of the stroke in the layer.
  public init(layerID: Layer.ID, index: Int) {
    self.layerID = layerID
    self.index = index
  }
}

/// Finds the strokes under a point, inside a rectangle or inside a lasso, across all the
/// visible layers of a page.
///
/// Like the eraser, it works on a stroke's recorded centerline plus half its pen width, so the
/// result does not depend on how the stroke is rendered. Hidden layers are never hit: their
/// ink is not on screen.
public enum HitTesting {
  /// The topmost stroke under a point.
  ///
  /// - Parameters:
  ///   - x: The horizontal position, in page points.
  ///   - y: The vertical position, in page points.
  ///   - tolerance: Extra reach around the ink, in points, so thin strokes are easy to tap.
  ///   - layers: The layers of the page, bottom to top.
  /// - Returns: The stroke drawn last among those within reach, or `nil` if there is none.
  public static func stroke(
    atX x: Double, y: Double, tolerance: Double, in layers: [Layer]
  ) -> StrokeReference? {
    for layer in layers.reversed() where layer.isVisible {
      for index in layer.strokes.indices.reversed() {
        let stroke = layer.strokes[index]
        let reach = stroke.pen.width / 2 + max(tolerance, 0)
        if distance(from: (x, y), to: stroke) <= reach {
          return StrokeReference(layerID: layer.id, index: index)
        }
      }
    }
    return nil
  }

  /// The strokes that touch a rectangle, like the rectangle selection of Xournal++.
  ///
  /// - Parameters:
  ///   - rectangle: The rectangle, in page points.
  ///   - layers: The layers of the page, bottom to top.
  /// - Returns: Every stroke of a visible layer with a part of its centerline in the rectangle.
  public static func strokes(
    in rectangle: StrokeBounds, of layers: [Layer]
  ) -> Set<StrokeReference> {
    select(from: layers) { stroke in
      let points = stroke.points
      if points.count == 1 { return rectangle.contains(points[0].x, points[0].y) }
      return zip(points, points.dropFirst()).contains {
        rectangle.intersectsSegment(($0.x, $0.y), ($1.x, $1.y))
      }
    }
  }

  /// The strokes entirely inside a lasso, like the region selection of Xournal++.
  ///
  /// - Parameters:
  ///   - lasso: The corners of the freehand outline, in order; it closes itself.
  ///   - layers: The layers of the page, bottom to top.
  /// - Returns: Every stroke of a visible layer whose points all lie inside the outline; empty
  ///   if the outline has fewer than three corners.
  public static func strokes(
    inLasso lasso: [(x: Double, y: Double)], of layers: [Layer]
  ) -> Set<StrokeReference> {
    guard lasso.count >= 3 else { return [] }
    return select(from: layers) { stroke in
      stroke.points.allSatisfy { contains(lasso, $0.x, $0.y) }
    }
  }

  /// The smallest rectangle containing the selected strokes, widened by half their pen width.
  ///
  /// - Parameters:
  ///   - references: The selected strokes.
  ///   - layers: The layers of the page.
  /// - Returns: The rectangle, or `nil` if no reference points to a stroke.
  public static func bounds(of references: Set<StrokeReference>, in layers: [Layer])
    -> StrokeBounds?
  {
    var result: StrokeBounds?
    for layer in layers {
      for reference in references where reference.layerID == layer.id {
        guard layer.strokes.indices.contains(reference.index) else { continue }
        let stroke = layer.strokes[reference.index]
        guard var box = stroke.bounds else { continue }
        let margin = stroke.pen.width / 2
        box = StrokeBounds(
          minX: box.minX - margin, minY: box.minY - margin, maxX: box.maxX + margin,
          maxY: box.maxY + margin)
        if let current = result {
          result = StrokeBounds(
            minX: min(current.minX, box.minX), minY: min(current.minY, box.minY),
            maxX: max(current.maxX, box.maxX), maxY: max(current.maxY, box.maxY))
        } else {
          result = box
        }
      }
    }
    return result
  }

  private static func select(
    from layers: [Layer], where matches: (Stroke) -> Bool
  ) -> Set<StrokeReference> {
    var result: Set<StrokeReference> = []
    for layer in layers where layer.isVisible {
      for (index, stroke) in layer.strokes.enumerated() where !stroke.isEmpty && matches(stroke) {
        result.insert(StrokeReference(layerID: layer.id, index: index))
      }
    }
    return result
  }

  /// The distance from a point to a stroke's centerline.
  private static func distance(from point: (x: Double, y: Double), to stroke: Stroke) -> Double {
    let points = stroke.points
    guard let first = points.first else { return .infinity }
    if points.count == 1 { return hypot(point.x - first.x, point.y - first.y) }
    return zip(points, points.dropFirst()).map {
      distance(from: point, toSegment: ($0.x, $0.y), ($1.x, $1.y))
    }.min() ?? .infinity
  }

  private static func distance(
    from p: (x: Double, y: Double), toSegment a: (Double, Double), _ b: (Double, Double)
  ) -> Double {
    let dx = b.0 - a.0
    let dy = b.1 - a.1
    let lengthSquared = dx * dx + dy * dy
    var t = 0.0
    if lengthSquared > 0 {
      t = min(max(((p.x - a.0) * dx + (p.y - a.1) * dy) / lengthSquared, 0), 1)
    }
    return hypot(p.x - (a.0 + t * dx), p.y - (a.1 + t * dy))
  }

  /// Whether a point is inside a polygon, by the even-odd rule.
  private static func contains(_ polygon: [(x: Double, y: Double)], _ x: Double, _ y: Double)
    -> Bool
  {
    var inside = false
    var previous = polygon[polygon.count - 1]
    for current in polygon {
      if (current.y > y) != (previous.y > y),
        x < (previous.x - current.x) * (y - current.y) / (previous.y - current.y) + current.x
      {
        inside.toggle()
      }
      previous = current
    }
    return inside
  }
}

extension StrokeBounds {
  /// Whether a point lies in the rectangle, edges included.
  func contains(_ x: Double, _ y: Double) -> Bool {
    x >= minX && x <= maxX && y >= minY && y <= maxY
  }

  /// Whether a segment has a part in the rectangle, found by clipping it against the four
  /// sides (Liang–Barsky).
  func intersectsSegment(_ a: (Double, Double), _ b: (Double, Double)) -> Bool {
    var low = 0.0
    var high = 1.0
    let dx = b.0 - a.0
    let dy = b.1 - a.1
    for (p, q) in [
      (-dx, a.0 - minX), (dx, maxX - a.0), (-dy, a.1 - minY), (dy, maxY - a.1),
    ] {
      if p == 0 {
        if q < 0 { return false }
        continue
      }
      let t = q / p
      if p < 0 { low = max(low, t) } else { high = min(high, t) }
    }
    return low <= high
  }
}
