import Testing

@testable import KakimoKit

@Suite struct PageLayoutTests {
  @Test func singleStacksOnePagePerRow() {
    #expect(PageLayout.single.rows(pageCount: 3) == [[0], [1], [2]])
  }

  @Test func pairsKeepsTheLastPageAlone() {
    #expect(PageLayout.pairs.rows(pageCount: 5) == [[0, 1], [2, 3], [4]])
  }

  @Test func horizontalPutsEverythingInOneRow() {
    #expect(PageLayout.horizontal.rows(pageCount: 4) == [[0, 1, 2, 3]])
    #expect(PageLayout.horizontal.scrollsHorizontally)
    #expect(!PageLayout.pairs.scrollsHorizontally)
  }

  @Test func columnsFillRowsAndClampBelowOne() {
    #expect(PageLayout.columns(3).rows(pageCount: 7) == [[0, 1, 2], [3, 4, 5], [6]])
    #expect(PageLayout.columns(0).rows(pageCount: 2) == [[0], [1]])
  }

  @Test func noPagesGiveNoRows() {
    #expect(PageLayout.pairs.rows(pageCount: 0).isEmpty)
  }

  @Test func everyPageAppearsOnceInEveryLayout() {
    for layout in [PageLayout.single, .pairs, .horizontal, .columns(4)] {
      #expect(layout.rows(pageCount: 11).flatMap { $0 } == Array(0..<11))
    }
  }

  @Test func rowOfMixedSizesIsAsTallAsTheTallestAndAsWideAsTheSum() {
    let row = PageLayout.rowSize(of: [.a4, .a5, .letter], spacing: 10)
    #expect(row.width == PageSize.a4.width + PageSize.a5.width + PageSize.letter.width + 20)
    #expect(row.height == max(PageSize.a4.height, PageSize.a5.height, PageSize.letter.height))
  }

  @Test func emptyRowHasNoSize() {
    let row = PageLayout.rowSize(of: [], spacing: 10)
    #expect(row.width == 0 && row.height == 0)
  }
}
