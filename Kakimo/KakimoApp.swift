import SwiftUI

/// The application entry point.
@main
struct KakimoApp: App {
  @FocusedValue(\.zoomActions) private var zoomActions

  var body: some Scene {
    // A plain window group until task 2.5 moves documents to NSDocument, which brings
    // opening, saving, autosave and versions.
    WindowGroup("Untitled") {
      DocumentView()
    }
    .defaultSize(width: 900, height: 1000)
    .commands {
      CommandGroup(after: .toolbar) {
        Button("Zoom In") { zoomActions?.zoomIn() }
          .keyboardShortcut("+", modifiers: .command)
          .disabled(zoomActions == nil)
        Button("Zoom Out") { zoomActions?.zoomOut() }
          .keyboardShortcut("-", modifiers: .command)
          .disabled(zoomActions == nil)
        Button("Actual Size") { zoomActions?.actualSize() }
          .keyboardShortcut("0", modifiers: .command)
          .disabled(zoomActions == nil)
        Button("Zoom to Fit") { zoomActions?.fit() }
          .keyboardShortcut("9", modifiers: .command)
          .disabled(zoomActions == nil)
      }
    }

    Settings {
      SettingsView()
    }
  }
}
