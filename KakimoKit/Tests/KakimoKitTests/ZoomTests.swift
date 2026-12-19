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
    let new = Zoom.offset(keeping: anchor, from: old, margin: 24, oldZoom: 1, newZoom: 2)
    let before = (old.x + anchor.x - 24) / 1
    let after = (new.x + anchor.x - 24) / 2
    #expect(abs(before - after) < 1e-9)
  }
}
