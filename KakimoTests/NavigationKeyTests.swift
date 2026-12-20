import AppKit
import Testing

@testable import Kakimo

/// The scrolling keys Xournal++ has and the scroll view does not: Shift-Up and Shift-Down step
/// a page, H, J, K and L scroll.
@MainActor
struct NavigationKeyTests {
  private func key(_ characters: String, code: UInt16, shift: Bool = false) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: shift ? .shift : [], timestamp: 0,
        windowNumber: 0, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
  }

  /// A canvas taller and wider than the scroll view around it, scrolled away from the top.
  private func scrolledCanvas() -> (StrokeInputView, NSScrollView) {
    let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
    scrollView.hasVerticalScroller = true
    scrollView.hasHorizontalScroller = true
    let canvas = StrokeInputView(frame: NSRect(x: 0, y: 0, width: 1000, height: 1000))
    scrollView.documentView = canvas
    scrollView.contentView.scroll(to: NSPoint(x: 300, y: 300))
    return (canvas, scrollView)
  }

  @Test func shiftArrowsStepAPage() throws {
    let canvas = StrokeInputView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
    var steps: [Int] = []
    canvas.onStepPage = { steps.append($0) }
    canvas.keyDown(with: try key("\u{F701}", code: 125, shift: true))
    canvas.keyDown(with: try key("\u{F700}", code: 126, shift: true))
    #expect(steps == [1, -1])
  }

  @Test func vimLettersScroll() throws {
    let (canvas, scrollView) = scrolledCanvas()
    let start = scrollView.contentView.bounds.origin
    canvas.keyDown(with: try key("j", code: 38))
    #expect(scrollView.contentView.bounds.origin.y > start.y)
    canvas.keyDown(with: try key("k", code: 40))
    canvas.keyDown(with: try key("k", code: 40))
    #expect(scrollView.contentView.bounds.origin.y < start.y)
    canvas.keyDown(with: try key("l", code: 37))
    #expect(scrollView.contentView.bounds.origin.x > start.x)
    canvas.keyDown(with: try key("h", code: 4))
    canvas.keyDown(with: try key("h", code: 4))
    #expect(scrollView.contentView.bounds.origin.x < start.x)
  }
}
