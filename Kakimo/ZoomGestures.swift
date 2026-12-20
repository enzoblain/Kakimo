import AppKit
import SwiftUI

/// Turns ⌘-scroll and the two-finger double tap over its view into zoom requests.
///
/// A local event monitor rather than a SwiftUI gesture: SwiftUI has no scroll-wheel event, and
/// the drawing views underneath own the pointer. Plain scrolling is left to the scroll view.
struct ZoomGestures: NSViewRepresentable {
  /// Called with the scroll delta (positive zooms in) and the pointer in this view's top-left
  /// coordinates, for a ⌘-scroll.
  let onScroll: (_ delta: Double, _ location: CGPoint) -> Void
  /// Called with the pointer for a smart-zoom double tap.
  let onSmartZoom: (_ location: CGPoint) -> Void

  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ view: NSView, context: Context) {
    context.coordinator.view = view
    context.coordinator.onScroll = onScroll
    context.coordinator.onSmartZoom = onSmartZoom
  }

  func makeCoordinator() -> Coordinator { Coordinator() }

  static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }

  final class Coordinator {
    weak var view: NSView?
    var onScroll: (Double, CGPoint) -> Void = { _, _ in }
    var onSmartZoom: (CGPoint) -> Void = { _ in }
    private var monitor: Any?

    init() {
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .smartMagnify]) {
        [weak self] event in
        guard let self, let view = self.view, event.window === view.window else { return event }
        let point = view.convert(event.locationInWindow, from: nil)
        let location = CGPoint(x: point.x, y: view.bounds.height - point.y)
        guard view.bounds.contains(point) else { return event }
        if event.type == .smartMagnify {
          self.onSmartZoom(location)
          return nil
        }
        guard event.modifierFlags.contains(.command) else { return event }
        self.onScroll(event.scrollingDeltaY, location)
        return nil
      }
    }

    func stop() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
    }

    deinit { stop() }
  }
}
