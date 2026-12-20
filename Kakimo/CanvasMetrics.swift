import CoreGraphics
import KakimoKit

/// The spacing of the canvas: the gap between pages and the extra scroll room around them.
///
/// Fits use only ``margin``, so the extra room never shrinks the pages; the layout, the scroll
/// offsets and the page tracking use ``contentMargin``, where the pages really start.
struct CanvasMetrics {
  /// The gap around and between pages, in points.
  var margin: CGFloat = 24
  /// The extra scroll room on every side, in points.
  var extraScroll: Double = 0

  /// The room between the canvas edge and the pages.
  var contentMargin: CGFloat { margin + extraScroll }

  /// The zoom at which a page width fills the viewport.
  func fitWidth(_ width: Double, in viewport: CGSize) -> Double {
    Zoom.fitWidth(width, in: viewport, margin: margin)
  }

  /// The zoom at which a whole page fits the viewport.
  func fitPage(_ page: PageSize, in viewport: CGSize) -> Double {
    Zoom.fit(page: page, in: viewport, margin: margin)
  }
}
