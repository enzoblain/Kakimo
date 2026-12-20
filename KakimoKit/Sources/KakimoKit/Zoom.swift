import CoreGraphics
import Foundation

/// The arithmetic of page zoom: limits, menu steps, fit and anchored scrolling.
///
/// A zoom factor of 1 shows the page at 100 %, one point per page point.
public enum Zoom {
  /// The smallest zoom factor, 25 %.
  public static let minimum: Double = 0.25
  /// The largest zoom factor, 400 %.
  public static let maximum: Double = 4
  /// The factor menu commands multiply or divide the zoom by.
  public static let step: Double = 1.25

  /// Returns the factor limited to the supported range.
  ///
  /// - Parameter factor: The requested zoom factor.
  /// - Returns: The factor within ``minimum`` and ``maximum``.
  public static func clamped(_ factor: Double) -> Double {
    min(max(factor, minimum), maximum)
  }

  /// Returns the zoom after one step in or out, as a menu command does.
  ///
  /// - Parameters:
  ///   - factor: The current zoom factor.
  ///   - zoomingIn: `true` to zoom in, `false` to zoom out.
  /// - Returns: The new zoom factor.
  public static func stepped(from factor: Double, zoomingIn: Bool) -> Double {
    clamped(zoomingIn ? factor * step : factor / step)
  }

  /// Returns the zoom at which a whole page fits a viewport, margins included.
  ///
  /// - Parameters:
  ///   - page: The page size, in points.
  ///   - viewport: The visible area, in points.
  ///   - margin: The space kept around the page, in points.
  /// - Returns: The zoom factor that fits the page.
  public static func fit(page: PageSize, in viewport: CGSize, margin: Double) -> Double {
    guard page.width > 0, page.height > 0 else { return 1 }
    let width = (viewport.width - 2 * margin) / page.width
    let height = (viewport.height - 2 * margin) / page.height
    return clamped(min(width, height))
  }

  /// Returns the zoom at which a page's width fills a viewport, as Xournal++'s fit does.
  ///
  /// - Parameters:
  ///   - width: The width to fit, in points at 100 %.
  ///   - viewport: The visible area, in points.
  ///   - margin: The space kept at each side, in points.
  /// - Returns: The zoom factor that fits the width.
  public static func fitWidth(_ width: Double, in viewport: CGSize, margin: Double) -> Double {
    guard width > 0 else { return 1 }
    return clamped((viewport.width - 2 * margin) / width)
  }

  /// Returns the zoom after a ⌘-scroll of `delta` points, as Ctrl-scroll does in Xournal++.
  ///
  /// - Parameters:
  ///   - factor: The current zoom factor.
  ///   - delta: The vertical scroll delta; positive zooms in.
  /// - Returns: The new zoom factor, 1 % per point of scroll, limited to the supported range.
  public static func scrolled(from factor: Double, delta: Double) -> Double {
    clamped(factor * exp(delta * 0.01))
  }

  /// Returns the scroll offset that keeps the page point under `anchor` still while zooming.
  ///
  /// The page sits `margin` points from the content edge, or centered when it is smaller
  /// than the viewport; both zooms use that rule to place it.
  ///
  /// - Parameters:
  ///   - anchor: The fixed point, in viewport coordinates (the viewport center for menu zoom,
  ///     the pinch location for a pinch).
  ///   - offset: The current scroll offset of the content.
  ///   - page: The page size, in points at 100 %.
  ///   - viewport: The visible area, in points.
  ///   - margin: The space around the page inside the content, in points.
  ///   - oldZoom: The zoom before the change.
  ///   - newZoom: The zoom after the change.
  /// - Returns: The scroll offset to apply with the new zoom.
  public static func offset(
    keeping anchor: CGPoint, from offset: CGPoint, page: PageSize, in viewport: CGSize,
    margin: Double, oldZoom: Double, newZoom: Double
  ) -> CGPoint {
    func axis(_ offset: Double, _ anchor: Double, _ page: Double, _ viewport: Double) -> Double {
      func origin(_ zoom: Double) -> Double { max(margin, (viewport - page * zoom) / 2) }
      let pagePoint = (offset + anchor - origin(oldZoom)) / oldZoom
      return max(0, pagePoint * newZoom + origin(newZoom) - anchor)
    }
    return CGPoint(
      x: axis(offset.x, anchor.x, page.width, viewport.width),
      y: axis(offset.y, anchor.y, page.height, viewport.height))
  }
}
