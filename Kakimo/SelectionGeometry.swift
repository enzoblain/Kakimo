import CoreGraphics
import Foundation
import KakimoKit

/// A grip of the selection box: eight to resize and one above the box to rotate.
enum SelectionHandle: CaseIterable {
  case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left, rotate
}

/// A change of the selection a drag asks for, applied as one undo step when the drag ends.
enum SelectionEdit: Equatable {
  case move(dx: Double, dy: Double)
  case resize(scaleX: Double, scaleY: Double, anchorX: Double, anchorY: Double)
  case rotate(angle: Double)
}

/// The box around the selection and what dragging its handles does.
///
/// Pure geometry in page points, so the drag math can be tested without a view.
struct SelectionGeometry {
  /// The smallest scale a drag may produce, so a handle dragged across the box cannot flip or
  /// collapse the strokes.
  static let minimumScale = 0.05
  /// How far the rotation handle sits above the box, in points.
  static let rotateDistance = 18.0

  /// The bounds of the selected strokes.
  let box: StrokeBounds

  private var center: CGPoint {
    CGPoint(x: (box.minX + box.maxX) / 2, y: (box.minY + box.maxY) / 2)
  }

  /// Where a handle sits.
  ///
  /// - Parameters:
  ///   - handle: The handle.
  ///   - zoom: The zoom, 1 being 100 %, so the rotation handle keeps its screen distance.
  /// - Returns: Its position in page points.
  func position(of handle: SelectionHandle, zoom: Double = 1) -> CGPoint {
    let midX = center.x
    let midY = center.y
    switch handle {
    case .topLeft: return CGPoint(x: box.minX, y: box.minY)
    case .top: return CGPoint(x: midX, y: box.minY)
    case .topRight: return CGPoint(x: box.maxX, y: box.minY)
    case .right: return CGPoint(x: box.maxX, y: midY)
    case .bottomRight: return CGPoint(x: box.maxX, y: box.maxY)
    case .bottom: return CGPoint(x: midX, y: box.maxY)
    case .bottomLeft: return CGPoint(x: box.minX, y: box.maxY)
    case .left: return CGPoint(x: box.minX, y: midY)
    case .rotate: return CGPoint(x: midX, y: box.minY - Self.rotateDistance / zoom)
    }
  }

  /// The handle under a point.
  ///
  /// - Parameters:
  ///   - point: A position in page points.
  ///   - tolerance: The reach of a handle, in page points.
  ///   - zoom: The zoom, 1 being 100 %.
  /// - Returns: The nearest handle within reach, or `nil`.
  func handle(at point: CGPoint, tolerance: Double, zoom: Double = 1) -> SelectionHandle? {
    SelectionHandle.allCases
      .map {
        (
          $0,
          hypot(position(of: $0, zoom: zoom).x - point.x, position(of: $0, zoom: zoom).y - point.y)
        )
      }
      .filter { $0.1 <= tolerance }
      .min { $0.1 < $1.1 }?.0
  }

  /// What dragging a handle from one point to another does.
  ///
  /// - Parameters:
  ///   - handle: The dragged handle.
  ///   - start: Where the drag began.
  ///   - point: The pointer now.
  ///   - snapsAngle: Whether a rotation snaps to 15° steps.
  /// - Returns: The edit, or `nil` when it would do nothing or collapse the selection.
  func edit(
    dragging handle: SelectionHandle, from start: CGPoint, to point: CGPoint,
    snapsAngle: Bool = false
  ) -> SelectionEdit? {
    if handle == .rotate {
      let before = atan2(start.y - center.y, start.x - center.x)
      var angle = atan2(point.y - center.y, point.x - center.x) - before
      if snapsAngle {
        let step = Double.pi / 12
        angle = (angle / step).rounded() * step
      }
      return angle == 0 ? nil : .rotate(angle: angle)
    }
    // Each handle fixes the opposite edge or corner and scales along the axes it controls.
    let movesLeft = [.topLeft, .left, .bottomLeft].contains(handle)
    let movesRight = [.topRight, .right, .bottomRight].contains(handle)
    let movesTop = [.topLeft, .top, .topRight].contains(handle)
    let movesBottom = [.bottomLeft, .bottom, .bottomRight].contains(handle)
    var scaleX = 1.0
    var scaleY = 1.0
    var anchorX = center.x
    var anchorY = center.y
    if movesLeft || movesRight {
      guard box.width > 1e-6 else { return nil }
      anchorX = movesLeft ? box.maxX : box.minX
      scaleX = (movesLeft ? anchorX - point.x : point.x - anchorX) / box.width
    }
    if movesTop || movesBottom {
      guard box.height > 1e-6 else { return nil }
      anchorY = movesTop ? box.maxY : box.minY
      scaleY = (movesTop ? anchorY - point.y : point.y - anchorY) / box.height
    }
    scaleX = max(scaleX, Self.minimumScale)
    scaleY = max(scaleY, Self.minimumScale)
    guard scaleX != 1 || scaleY != 1 else { return nil }
    return .resize(scaleX: scaleX, scaleY: scaleY, anchorX: anchorX, anchorY: anchorY)
  }

  /// The transform that previews an edit.
  ///
  /// - Parameter edit: The edit being dragged.
  /// - Returns: The same map the page will apply when the drag ends.
  func transform(for edit: SelectionEdit) -> StrokeTransform {
    switch edit {
    case .move(let dx, let dy):
      StrokeTransform(translateX: dx, translateY: dy)
    case .resize(let scaleX, let scaleY, let anchorX, let anchorY):
      StrokeTransform(anchorX: anchorX, anchorY: anchorY, scaleX: scaleX, scaleY: scaleY)
    case .rotate(let angle):
      StrokeTransform(anchorX: center.x, anchorY: center.y, rotation: angle)
    }
  }
}

extension Page {
  /// Applies a selection edit as one undo step.
  ///
  /// - Parameter edit: The edit a drag produced.
  func apply(_ edit: SelectionEdit) {
    switch edit {
    case .move(let dx, let dy): moveSelection(dx: dx, dy: dy)
    case .resize(let scaleX, let scaleY, let anchorX, let anchorY):
      resizeSelection(scaleX: scaleX, scaleY: scaleY, anchorX: anchorX, anchorY: anchorY)
    case .rotate(let angle): rotateSelection(by: angle)
    }
  }
}
