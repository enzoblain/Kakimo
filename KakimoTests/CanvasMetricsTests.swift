import CoreGraphics
import KakimoKit
import Testing

@testable import Kakimo

struct CanvasMetricsTests {
  @Test func extraScrollDoesNotChangeTheFits() {
    let window = CGSize(width: 1200, height: 900)
    let plain = CanvasMetrics(extraScroll: 0)
    let roomy = CanvasMetrics(extraScroll: 500)
    #expect(
      roomy.fitWidth(PageSize.a4.width, in: window) == plain.fitWidth(PageSize.a4.width, in: window)
    )
    #expect(roomy.fitPage(.a4, in: window) == plain.fitPage(.a4, in: window))
    #expect(roomy.contentMargin == plain.contentMargin + 500)
  }
}
