import AppKit
import KakimoKit
import Testing

@testable import Kakimo

/// Drives the page's input view with mouse events and checks the stroke it hands over keeps
/// every sample it was given, unchanged when stabilizing is off. The events are handed to the
/// view directly: what AppKit's queue would merge is covered by the coalescing check.
@MainActor
struct StrokeInputTests {
  /// Runs `body` with the default drawing and input settings, then puts the user's back: the
  /// test host shares the app's preferences.
  private func withDefaultSettings(_ body: () throws -> Void) rethrows {
    let drawing = DrawingSettingsStore.shared.settings
    let input = InputSettingsStore.shared.settings
    DrawingSettingsStore.shared.settings = DrawingSettings()
    InputSettingsStore.shared.settings = InputSettings()
    defer {
      DrawingSettingsStore.shared.settings = drawing
      InputSettingsStore.shared.settings = input
    }
    try body()
  }

  /// A page-sized input view in a window, and the strokes it commits.
  private func makePage() -> (view: StrokeInputView, window: NSWindow, strokes: () -> [Stroke]) {
    let size = CGSize(width: 600, height: 800)
    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled],
      backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let view = StrokeInputView(frame: CGRect(origin: .zero, size: size))
    view.pageSize = size
    view.tool = .pen
    window.contentView = view
    var committed: [Stroke] = []
    view.onStroke = { committed.append($0) }
    return (view, window, { committed })
  }

  private func event(
    _ type: NSEvent.EventType, at point: CGPoint, time: TimeInterval, in window: NSWindow
  ) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: time,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
        pressure: 1))
  }

  /// Draws one stroke through `points`, one drag event every 2 ms: faster than any pen reports.
  private func draw(_ points: [CGPoint], on view: StrokeInputView, in window: NSWindow) throws {
    var time = ProcessInfo.processInfo.systemUptime
    view.mouseDown(with: try event(.leftMouseDown, at: points[0], time: time, in: window))
    for point in points.dropFirst() {
      time += 0.002
      view.mouseDragged(with: try event(.leftMouseDragged, at: point, time: time, in: window))
    }
    view.mouseUp(
      with: try event(.leftMouseUp, at: points[points.count - 1], time: time, in: window))
  }

  @Test func appTurnsOffMouseCoalescing() {
    // Coalesced drags would reach the view as one event, whatever the view does with them.
    #expect(!NSEvent.isMouseCoalescingEnabled)
  }

  @Test func quickZigzagsKeepEveryPoint() throws {
    try withDefaultSettings {
      let page = makePage()
      defer { page.window.close() }
      let zigzag = (0..<5).map { CGPoint(x: 100 + Double($0) * 20, y: $0 % 2 == 0 ? 100 : 160) }
      // The same quick drag several times in a row: each stroke keeps all its points, exactly
      // where they were drawn, whatever was committed just before.
      for round in 0..<4 {
        let shifted = zigzag.map { CGPoint(x: $0.x, y: $0.y + Double(round) * 100) }
        try draw(shifted, on: page.view, in: page.window)
      }
      let strokes = page.strokes()
      try #require(strokes.count == 4)
      for (round, stroke) in strokes.enumerated() {
        let expected = zigzag.map {
          page.view.convert(CGPoint(x: $0.x, y: $0.y + Double(round) * 100), from: nil)
        }
        #expect(stroke.points.map { CGPoint(x: $0.x, y: $0.y) } == expected)
      }
    }
  }

  @Test func rectangleDrawnByHandKeepsItsCorners() throws {
    try withDefaultSettings {
      let page = makePage()
      defer { page.window.close() }
      var outline: [CGPoint] = []
      for corner in [(100.0, 100.0), (300, 100), (300, 250), (100, 250), (100, 100)] {
        let point = CGPoint(x: corner.0, y: corner.1)
        if let last = outline.last {
          for step in 1...10 {
            let t = Double(step) / 10
            outline.append(
              CGPoint(x: last.x + (point.x - last.x) * t, y: last.y + (point.y - last.y) * t))
          }
        } else {
          outline.append(point)
        }
      }
      try draw(outline, on: page.view, in: page.window)
      let stroke = try #require(page.strokes().first)
      #expect(stroke.points.count == outline.count)
      // With stabilizing off, the corners stay exactly where they were drawn.
      let corners = [stroke.points[10], stroke.points[20], stroke.points[30]]
      #expect(
        corners.map { CGPoint(x: $0.x, y: $0.y) }
          == [CGPoint(x: 300, y: 100), CGPoint(x: 300, y: 250), CGPoint(x: 100, y: 250)].map {
            page.view.convert($0, from: nil)
          })
    }
  }
}
