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

  @Test func rowsLayoutSpreadsPagesOverTheRequestedRows() {
    #expect(PageLayout.rows(2).rows(pageCount: 5) == [[0, 1, 2], [3, 4]])
    #expect(PageLayout.rows(0).rows(pageCount: 2) == [[0, 1]])
  }

  @Test func firstPageOffsetLeavesACoverAlone() {
    let arrangement = PageArrangement(layout: .pairs, firstPageOffset: 1)
    #expect(arrangement.rows(pageCount: 5) == [[0], [1, 2], [3, 4]])
    #expect(PageArrangement(layout: .single, firstPageOffset: 3).rows(pageCount: 2) == [[0], [1]])
    #expect(
      PageArrangement(layout: .columns(3), firstPageOffset: 9).rows(pageCount: 4) == [
        [0], [1, 2, 3],
      ])
  }

  @Test func readingOrderOptionsReverseRowsAndPages() {
    let rtl = PageArrangement(layout: .pairs, rightToLeft: true)
    #expect(rtl.rows(pageCount: 3) == [[1, 0], [2]])
    let up = PageArrangement(layout: .pairs, bottomToTop: true)
    #expect(up.rows(pageCount: 3) == [[2], [0, 1]])
    let strip = PageArrangement(layout: .horizontal, rightToLeft: true)
    #expect(strip.rows(pageCount: 3) == [[2, 1, 0]])
  }

  @Test func everyArrangementShowsEveryPageOnce() {
    for offset in 0...2 {
      for flags in [false, true] {
        let a = PageArrangement(
          layout: .columns(3), firstPageOffset: offset, rightToLeft: flags, bottomToTop: flags)
        #expect(a.rows(pageCount: 10).flatMap { $0 }.sorted() == Array(0..<10))
      }
    }
  }
}
