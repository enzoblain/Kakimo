import CoreGraphics
import Testing

@testable import KakimoKit

@Suite struct ZoomTests {
  @Test func clampsToRange() {
    #expect(Zoom.clamped(10) == 4)
    #expect(Zoom.clamped(0.01) == 0.25)
    #expect(Zoom.stepped(from: 4, zoomingIn: true) == 4)
    #expect(Zoom.stepped(from: 1, zoomingIn: true) == 1.25)
    #expect(Zoom.stepped(from: 1.25, zoomingIn: false) == 1)
  }

  @Test func fitUsesTheTighterAxis() {
    let page = PageSize(width: 100, height: 200)
    let zoom = Zoom.fit(page: page, in: CGSize(width: 1000, height: 424), margin: 12)
    #expect(zoom == 2)
  }

  @Test func anchorStaysUnderTheSamePagePoint() {
    let anchor = CGPoint(x: 300, y: 200)
    let old = CGPoint(x: 100, y: 50)
    let new = Zoom.offset(
      keeping: anchor, from: old, page: PageSize(width: 300, height: 400),
      in: CGSize(width: 200, height: 200), margin: 24, oldZoom: 1, newZoom: 2)
    let before = (old.x + anchor.x - 24) / 1
    let after = (new.x + anchor.x - 24) / 2
    #expect(abs(before - after) < 1e-9)
  }

  @Test func centeredPageKeepsItsPointUnderTheAnchor() {
    let page = PageSize(width: 100, height: 100)
    let viewport = CGSize(width: 400, height: 400)
    let anchor = CGPoint(x: 200, y: 200)
    // At 100 % the page is centered at 150...250, so the viewport center is page point 50.
    let new = Zoom.offset(
      keeping: anchor, from: .zero, page: page, in: viewport, margin: 24, oldZoom: 1, newZoom: 4)
    // The zoomed page is 400 wide, so it starts at the margin: point 50 sits at 24 + 200.
    #expect(abs(new.x - 24) < 1e-9)
    #expect(abs(new.y - 24) < 1e-9)
  }

  @Test func fitWidthFillsTheViewportAndClamps() {
    #expect(Zoom.fitWidth(500, in: CGSize(width: 548, height: 100), margin: 24) == 1)
    #expect(Zoom.fitWidth(10, in: CGSize(width: 1000, height: 100), margin: 0) == Zoom.maximum)
    #expect(Zoom.fitWidth(0, in: CGSize(width: 1000, height: 100), margin: 0) == 1)
  }

  @Test func scrollZoomIsSymmetricAndClamped() {
    #expect(Zoom.scrolled(from: 1, delta: 0) == 1)
    let there = Zoom.scrolled(from: 1, delta: 10)
    #expect(there > 1)
    #expect(abs(Zoom.scrolled(from: there, delta: -10) - 1) < 1e-9)
    #expect(Zoom.scrolled(from: 1, delta: 10_000) == Zoom.maximum)
  }
}
