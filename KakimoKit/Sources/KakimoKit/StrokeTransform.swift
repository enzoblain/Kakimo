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
    transformed(by: transform, scalingWidth: false)
  }

  /// Returns the stroke moved by a transform, optionally scaling its pen width with it.
  ///
  /// - Parameters:
  ///   - transform: The map to apply.
  ///   - scalingWidth: Whether the pen width follows the geometric mean of the scale factors.
  /// - Returns: The moved stroke.
  public func transformed(by transform: StrokeTransform, scalingWidth: Bool) -> Stroke {
    var copy = self
    copy.mapPoints { point in
      let moved = transform.apply(x: point.x, y: point.y)
      point.x = moved.x
      point.y = moved.y
    }
    if scalingWidth {
      var pen = copy.pen
      pen.width *= (abs(transform.scaleX * transform.scaleY)).squareRoot()
      copy = Stroke(rebuilding: copy.points, from: copy, pen: pen)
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

  fileprivate init(rebuilding points: [StrokePoint], from other: Stroke, pen: Pen? = nil) {
    self.init(pen: pen ?? other.pen, isPolyline: other.isPolyline, rawPoints: points)
  }
}

/// Strokes and objects held for pasting: a copy of the selection, detached from the page it
/// came from.
public struct StrokeClipboard: Hashable, Sendable, Codable {
  /// The copied strokes, in drawing order.
  public let strokes: [Stroke]
  /// The copied text boxes, bottom first.
  public let textBoxes: [TextBox]
  /// The copied pictures, bottom first.
  public let images: [PageImage]
  /// The copied formulas, bottom first.
  public let formulas: [PageFormula]
  /// The files the pictures and formulas draw from, by attachment name, so they can be pasted
  /// into another document. Empty for a copy that stays in its document.
  public let attachments: [String: Data]

  /// Creates a clipboard.
  ///
  /// - Parameters:
  ///   - strokes: The strokes to hold.
  ///   - textBoxes: The text boxes to hold.
  ///   - images: The pictures to hold.
  ///   - formulas: The formulas to hold.
  ///   - attachments: The files of the pictures and formulas, by attachment name.
  public init(
    strokes: [Stroke], textBoxes: [TextBox] = [], images: [PageImage] = [],
    formulas: [PageFormula] = [], attachments: [String: Data] = [:]
  ) {
    self.strokes = strokes
    self.textBoxes = textBoxes
    self.images = images
    self.formulas = formulas
    self.attachments = attachments
  }

  /// Whether the clipboard holds nothing to paste.
  public var isEmpty: Bool {
    strokes.isEmpty && textBoxes.isEmpty && images.isEmpty && formulas.isEmpty
  }

  /// The same content with the files it needs, taken from a document's attachments.
  ///
  /// - Parameter files: The document's attachments.
  /// - Returns: The clipboard with the attachments its pictures and formulas name.
  public func including(attachmentsFrom files: [String: Data]) -> StrokeClipboard {
    var needed: [String: Data] = [:]
    for name in images.map(\.attachment) + formulas.map(\.attachment) {
      needed[name] = files[name]
    }
    return StrokeClipboard(
      strokes: strokes, textBoxes: textBoxes, images: images, formulas: formulas,
      attachments: needed)
  }

  /// The smallest rectangle holding the content: the strokes' centerlines and the objects'
  /// frames.
  public var bounds: StrokeBounds? {
    var result: StrokeBounds?
    func add(_ box: StrokeBounds) { result = result.map { $0.union(box) } ?? box }
    for box in strokes.compactMap(\.bounds) { add(box) }
    for frame in textBoxes.map(\.frame) + images.map(\.frame) + formulas.map(\.frame) {
      let f = frame.standardized
      add(StrokeBounds(minX: f.minX, minY: f.minY, maxX: f.maxX, maxY: f.maxY))
    }
    return result
  }

  private enum CodingKeys: String, CodingKey {
    case strokes, textBoxes, images, formulas, attachments
  }

  /// Decodes a clipboard; every list but the strokes may be missing.
  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      strokes: try c.decodeIfPresent([Stroke].self, forKey: .strokes) ?? [],
      textBoxes: try c.decodeIfPresent([TextBox].self, forKey: .textBoxes) ?? [],
      images: try c.decodeIfPresent([PageImage].self, forKey: .images) ?? [],
      formulas: try c.decodeIfPresent([PageFormula].self, forKey: .formulas) ?? [],
      attachments: try c.decodeIfPresent([String: Data].self, forKey: .attachments) ?? [:])
  }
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
