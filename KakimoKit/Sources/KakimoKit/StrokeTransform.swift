import Foundation

/// An affine map of page points: scale, then rotation, both around an anchor, then a move.
///
/// Strokes keep their pen when transformed; only point positions change, so the width, pressure
/// and timing of the ink are untouched.
public struct StrokeTransform: Hashable, Sendable {
  /// The point that stays fixed by the scale and the rotation.
  public var anchorX: Double
  /// The vertical coordinate of the anchor.
  public var anchorY: Double
  /// The horizontal scale factor.
  public var scaleX: Double
  /// The vertical scale factor.
  public var scaleY: Double
  /// The rotation in radians, clockwise on screen (the page's y axis points down).
  public var rotation: Double
  /// The horizontal move, in points, applied last.
  public var translateX: Double
  /// The vertical move, in points, applied last.
  public var translateY: Double

  /// Creates a transform; the defaults leave points where they are.
  ///
  /// - Parameters:
  ///   - anchorX: Horizontal coordinate of the fixed point of scale and rotation.
  ///   - anchorY: Vertical coordinate of the fixed point of scale and rotation.
  ///   - scaleX: Horizontal scale factor.
  ///   - scaleY: Vertical scale factor.
  ///   - rotation: Rotation in radians.
  ///   - translateX: Horizontal move.
  ///   - translateY: Vertical move.
  public init(
    anchorX: Double = 0, anchorY: Double = 0, scaleX: Double = 1, scaleY: Double = 1,
    rotation: Double = 0, translateX: Double = 0, translateY: Double = 0
  ) {
    self.anchorX = anchorX
    self.anchorY = anchorY
    self.scaleX = scaleX
    self.scaleY = scaleY
    self.rotation = rotation
    self.translateX = translateX
    self.translateY = translateY
  }

  /// Maps a position.
  ///
  /// - Parameters:
  ///   - x: The horizontal coordinate.
  ///   - y: The vertical coordinate.
  /// - Returns: The transformed position.
  public func apply(x: Double, y: Double) -> (x: Double, y: Double) {
    let dx = (x - anchorX) * scaleX
    let dy = (y - anchorY) * scaleY
    let c = cos(rotation)
    let s = sin(rotation)
    return (
      anchorX + dx * c - dy * s + translateX,
      anchorY + dx * s + dy * c + translateY
    )
  }
}

extension Stroke {
  /// Returns the stroke with every point mapped by a transform; the pen is unchanged.
  ///
  /// - Parameter transform: The map to apply.
  /// - Returns: The moved stroke.
  public func transformed(by transform: StrokeTransform) -> Stroke {
    var copy = self
    copy.mapPoints { point in
      let moved = transform.apply(x: point.x, y: point.y)
      point.x = moved.x
      point.y = moved.y
    }
    return copy
  }

  /// Edits every point in place. Positions may change, so the fold-in rules of ``append(_:)``
  /// do not apply: the points were already cleaned when recorded.
  fileprivate mutating func mapPoints(_ body: (inout StrokePoint) -> Void) {
    var mapped = points
    for index in mapped.indices { body(&mapped[index]) }
    self = Stroke(rebuilding: mapped, from: self)
  }

  fileprivate init(rebuilding points: [StrokePoint], from other: Stroke) {
    self.init(pen: other.pen, isPolyline: other.isPolyline, rawPoints: points)
  }
}

/// Strokes held for pasting: a copy of the selection, detached from the page it came from.
public struct StrokeClipboard: Hashable, Sendable {
  /// The copied strokes, in drawing order.
  public let strokes: [Stroke]

  /// Creates a clipboard.
  ///
  /// - Parameter strokes: The strokes to hold.
  public init(strokes: [Stroke]) { self.strokes = strokes }
}

/// Where a selection moves in the drawing order.
public enum ZOrderMove: Sendable {
  /// Above every other stroke of its layer.
  case toFront
  /// Below every other stroke of its layer.
  case toBack
  /// Above the next stroke of its layer.
  case forward
  /// Below the previous stroke of its layer.
  case backward
}
