import AppKit
import KakimoKit
import SwiftUI

/// The Shortcuts pane: one row per command, with a recorder to change its key combination.
struct ShortcutSettingsView: View {
  @Bindable private var store = ShortcutStore.shared
  @State private var recording: ShortcutCommand?
  @State private var message: LocalizedStringResource?

  var body: some View {
    Form {
      Section {
        ForEach(ShortcutCommand.allCases, id: \.self) { command in
          row(command)
        }
      } footer: {
        if let message {
          Label(String(localized: message), systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        } else {
          Text("Click a shortcut, then press the new keys. Escape cancels, Delete removes it.")
        }
      }
      Section {
        Button("Restore Defaults") {
          store.map.resetAll()
          message = nil
        }
        .disabled(store.map == ShortcutMap())
      }
    }
    .formStyle(.grouped)
  }

  private func row(_ command: ShortcutCommand) -> some View {
    LabeledContent(command.title) {
      HStack {
        Button {
          message = nil
          recording = recording == command ? nil : command
        } label: {
          Text(label(for: command))
            .monospaced()
            .frame(minWidth: 90)
        }
        .background(
          ShortcutRecorder(isActive: recording == command) { recorded in
            finish(command, recorded)
          }
        )
        Button("Reset", systemImage: "arrow.counterclockwise") {
          message = nil
          do {
            try store.map.reset(command)
          } catch {
            report(error, shortcut: command.defaultShortcut)
          }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .help("Restore the default shortcut")
        .disabled(!store.map.isCustomized(command))
      }
    }
  }

  private func label(for command: ShortcutCommand) -> String {
    if recording == command { return String(localized: "Press keys…") }
    return store.map.shortcut(for: command)?.display ?? String(localized: "None")
  }

  private func finish(_ command: ShortcutCommand, _ recorded: ShortcutRecorder.Recorded) {
    recording = nil
    let shortcut: KeyShortcut
    switch recorded {
    case .cancel: return
    case .clear:
      store.map.remove(command)
      return
    case .keys(let keys): shortcut = keys
    }
    var updated = store.map
    do {
      try updated.set(shortcut, for: command)
      store.map = updated
    } catch {
      report(error, shortcut: shortcut)
    }
  }

  private func report(_ error: Error, shortcut: KeyShortcut? = nil) {
    switch error as? ShortcutError {
    case .conflict(let other):
      let name = String(localized: other.title)
      let keys = shortcut?.display ?? other.defaultShortcut.display
      message = "\(keys) is already used by \(name)."
    case .reserved:
      message = "That shortcut is reserved by macOS or a standard menu."
    default:
      message = "Use ⌘, ⌃ or ⌥ with a letter, number, symbol or arrow key."
    }
  }
}

/// Listens for the next key press while active, as a menu-style shortcut recorder does.
private struct ShortcutRecorder: NSViewRepresentable {
  let isActive: Bool
  let onRecord: (Recorded) -> Void

  /// What the user pressed while recording.
  enum Recorded {
    case keys(KeyShortcut)
    /// Delete: leave the command without a shortcut.
    case clear
    /// Escape: keep the current shortcut.
    case cancel
  }

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ view: NSView, context: Context) {
    context.coordinator.view = view
    context.coordinator.onRecord = onRecord
    context.coordinator.setActive(isActive)
  }

  static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
    coordinator.setActive(false)
  }

  final class Coordinator {
    var onRecord: (Recorded) -> Void = { _ in }
    /// The recorder's view, whose window is the only one whose key presses are recorded.
    weak var view: NSView?
    private var monitor: Any?

    func setActive(_ active: Bool) {
      if active, monitor == nil {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
          // A local monitor sees the key presses of every window of the app: those meant for a
          // document window pass through untouched.
          guard let self, let window = self.view?.window, event.window === window else {
            return event
          }
          self.handle(event)
          return nil
        }
      } else if !active, let monitor {
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
      }
    }

    private func handle(_ event: NSEvent) {
      switch event.keyCode {
      case 53: onRecord(.cancel)  // Escape
      case 51, 117: onRecord(.clear)  // Delete, forward delete
      default:
        if let shortcut = KeyShortcut(event: event) { onRecord(.keys(shortcut)) }
      }
    }
  }
}
