import CoreGraphics
import Testing

@testable import KakimoKit

@Suite("Page navigation")
struct PageNavigationTests {
  private let sizes = [PageSize](repeating: PageSize(width: 100, height: 200), count: 4)

  @Test("a vertical stack picks the page under the point")
  func verticalStack() {
    let rows = PageLayout.single.rows(pageCount: 4)
    func page(_ y: Double) -> Int? {
      PageNavigation.page(
        at: CGPoint(x: 50, y: y), rows: rows, sizes: sizes, zoom: 1, margin: 10,
        canvasWidth: 120, horizontal: false)
    }
    #expect(page(0) == 0)
    #expect(page(100) == 0)
    // Page 1 starts at 10 + 200 + 10.
    #expect(page(220) == 1)
    #expect(page(5000) == 3)
  }

  @Test("pairs choose by the horizontal position inside a row")
  func pairs() {
    let rows = PageLayout.pairs.rows(pageCount: 4)
    func page(_ x: Double) -> Int? {
      PageNavigation.page(
        at: CGPoint(x: x, y: 300), rows: rows, sizes: sizes, zoom: 1, margin: 10,
        canvasWidth: 230, horizontal: false)
    }
    // The second row is 210 wide in 230: it starts at 10.
    #expect(page(30) == 2)
    #expect(page(150) == 3)
  }

  @Test("the zoom scales the pages")
  func zoomed() {
    let rows = PageLayout.single.rows(pageCount: 4)
    let result = PageNavigation.page(
      at: CGPoint(x: 10, y: 250), rows: rows, sizes: sizes, zoom: 2, margin: 10,
      canvasWidth: 300, horizontal: false)
    #expect(result == 0)
  }

  @Test("a horizontal strip chooses by x")
  func strip() {
    let rows = PageLayout.horizontal.rows(pageCount: 4)
    let result = PageNavigation.page(
      at: CGPoint(x: 250, y: 50), rows: rows, sizes: sizes, zoom: 1, margin: 10,
      canvasWidth: 100, horizontal: true)
    // Pages start at 10, 120, 230, 340.
    #expect(result == 2)
  }

  @Test("a centered horizontal strip is measured from its own left edge")
  func centeredStrip() {
    let wide = [PageSize](repeating: PageSize(width: 600, height: 200), count: 2)
    let rows = PageLayout.horizontal.rows(pageCount: 2)
    // Strip is 1210 wide in 1600: pages start at 195 and 805.
    let result = PageNavigation.page(
      at: CGPoint(x: 800, y: 50), rows: rows, sizes: wide, zoom: 1, margin: 10,
      canvasWidth: 1600, horizontal: true)
    #expect(result == 0)
  }

  @Test("no pages gives no page")
  func empty() {
    #expect(
      PageNavigation.page(
        at: .zero, rows: [], sizes: [], zoom: 1, margin: 10, canvasWidth: 100, horizontal: false)
        == nil)
  }

  @Test("annotated pages are found in both directions")
  func annotated() {
    let flags = [false, true, false, false, true, false]
    #expect(PageNavigation.annotatedPage(from: 1, annotated: flags, forward: true) == 4)
    #expect(PageNavigation.annotatedPage(from: 4, annotated: flags, forward: false) == 1)
    #expect(PageNavigation.annotatedPage(from: 4, annotated: flags, forward: true) == nil)
    #expect(PageNavigation.annotatedPage(from: 0, annotated: flags, forward: false) == nil)
    #expect(PageNavigation.annotatedPage(from: 5, annotated: flags, forward: true) == nil)
  }

  @Test("Forward returns from Back and is cleared by a new jump")
  func forward() {
    let pages = [1, 2, 3]
    var history = PageHistory<Int>()
    history.record(leaving: 1, for: 3)
    #expect(history.goBack(among: pages, from: 3) == 0)
    #expect(history.canGoForward(among: pages))
    #expect(history.goForward(among: pages, from: 1) == 2)
    #expect(history.goBack(among: pages, from: 3) == 0)
    history.record(leaving: 1, for: 2)
    #expect(!history.canGoForward(among: pages))
  }

  @Test("the laser settings pick a size per variant")
  func laser() {
    var settings = LaserSettings()
    #expect(settings.makePointer().radius == 5)
    settings.variant = .highlighter
    settings.sizeIndex[.highlighter] = 4
    let pointer = settings.makePointer()
    #expect(pointer.radius == 26)
    #expect(pointer.color == settings.highlighterColor)
    #expect(LaserSettings(fadeDuration: 99).fadeDuration == 3)
  }

  @Test("the middle button is the hand by default")
  func middleButton() {
    #expect(InputSettings().assignment(for: .mouseMiddle) == .hand)
  }
}

struct PageNavigationOuterMarginTests {
  @Test func extraOuterMarginDoesNotChangeTheGapBetweenRows() {
    let size = PageSize(width: 100, height: 100)
    // Two rows; outer 524, gap 24: the second page starts at 524 + 100 + 24 = 648.
    let page = PageNavigation.page(
      at: CGPoint(x: 600, y: 660), rows: [[0], [1]], sizes: [size, size], zoom: 1, margin: 24,
      outerMargin: 524, canvasWidth: 1248, horizontal: false)
    #expect(page == 1)
  }
}
