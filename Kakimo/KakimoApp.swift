import KakimoKit
import SwiftUI

/// The application entry point.
@main
struct KakimoApp: App {
  @FocusedValue(\.zoomActions) private var zoomActions
  @FocusedValue(\.pageActions) private var pageActions

  var body: some Scene {
    // A plain window group until task 2.5 moves documents to NSDocument, which brings
    // opening, saving, autosave and versions.
    WindowGroup("Untitled", for: NewDocumentRequest.self) { $request in
      DocumentView(templateID: request.templateID)
    } defaultValue: {
      NewDocumentRequest()
    }
    .defaultSize(width: 900, height: 1000)
    .commands {
      CommandMenu("Page") {
        Button("New Page") { pageActions?.add() }
          .keyboardShortcut("n", modifiers: [.command, .shift])
          .disabled(pageActions == nil)
        Button("Duplicate Page") { pageActions?.duplicate() }
          .disabled(pageActions == nil)
        Button("Delete Page") { pageActions?.delete() }
          .disabled(!(pageActions?.canDelete ?? false))
        Divider()
        Button("Move Page Up") { pageActions?.moveUp() }
          .keyboardShortcut(.upArrow, modifiers: [.command, .option])
          .disabled(!(pageActions?.canMoveUp ?? false))
        Button("Move Page Down") { pageActions?.moveDown() }
          .keyboardShortcut(.downArrow, modifiers: [.command, .option])
          .disabled(!(pageActions?.canMoveDown ?? false))
        Divider()
        PaperCommands(actions: pageActions)
        Divider()
        TemplateCommands(actions: pageActions)
      }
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
  }
}
