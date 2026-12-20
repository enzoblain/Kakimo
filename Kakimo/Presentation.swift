import AppKit
import SwiftUI

/// What a key press does while a document is presented.
enum PresentationCommand: Equatable {
  case next, previous, first, last, exit

  /// The command a key triggers, `nil` for keys the presentation ignores.
  ///
  /// Clickers send Page Up and Page Down, or the arrow keys, and some send Return or Space;
  /// the mapping covers all of them.
  /// - Parameter keyCode: The hardware key code of the event.
  /// - Returns: The command, or `nil` when the key means nothing here.
  static func forKey(_ keyCode: UInt16) -> PresentationCommand? {
    switch keyCode {
    case 124, 125, 121, 49, 36, 76, 45:  // →, ↓, Page Down, Space, Return, Enter, N
      .next
    case 123, 126, 116, 51, 35:  // ←, ↑, Page Up, Delete, P
      .previous
    case 115: .first  // Home
    case 119: .last  // End
    case 53: .exit  // Esc
    default: nil
    }
  }
}

/// Listens for the presentation keys of one window while it is on screen.
///
/// A local event monitor rather than a SwiftUI key handler: the drawing view owns the keyboard
/// focus, and a clicker must work whatever has it.
struct PresentationKeys: NSViewRepresentable {
  /// Called with each command, on the main thread.
  let onCommand: (PresentationCommand) -> Void

  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ view: NSView, context: Context) {
    context.coordinator.view = view
    context.coordinator.onCommand = onCommand
  }

  func makeCoordinator() -> Coordinator { Coordinator() }

  static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
    coordinator.stop()
  }

  final class Coordinator {
    weak var view: NSView?
    var onCommand: (PresentationCommand) -> Void = { _ in }
    private var monitor: Any?

    init() {
      monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
        guard let self, let window = self.view?.window, event.window === window,
          event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
          let command = PresentationCommand.forKey(event.keyCode)
        else { return event }
        self.onCommand(command)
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

/// The window the view is in, to enter and leave full screen with the presentation.
struct WindowReader: NSViewRepresentable {
  /// Receives the window once the view has one.
  let onWindow: (NSWindow) -> Void

  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    DispatchQueue.main.async { if let window = view.window { onWindow(window) } }
    return view
  }

  func updateNSView(_ view: NSView, context: Context) {}
}

/// The presentation commands of the focused document window, called by the View menu.
struct PresentationActions {
  var isPresenting: Bool
  var toggle: () -> Void
}

private struct PresentationActionsKey: FocusedValueKey {
  typealias Value = PresentationActions
}

extension FocusedValues {
  /// The focused window's presentation commands, `nil` when no document is focused.
  var presentationActions: PresentationActions? {
    get { self[PresentationActionsKey.self] }
    set { self[PresentationActionsKey.self] = newValue }
  }
}
