import Testing

@testable import KakimoKit

struct PageSizeTests {
  @Test func millimetresConvertToPoints() {
    let size = PageSize(widthInMillimetres: 25.4, heightInMillimetres: 50.8)
    #expect(size == PageSize(width: 72, height: 144))
  }

  @Test func a4MatchesItsPDFSize() {
    // PDF producers write A4 as 595.276 × 841.89 points.
    #expect(abs(PageSize.a4.width - 595.276) < 0.001)
    #expect(abs(PageSize.a4.height - 841.89) < 0.001)
  }
}
