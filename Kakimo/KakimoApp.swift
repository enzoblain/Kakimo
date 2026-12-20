import KakimoKit
import SwiftUI

/// The application entry point.
@main
struct KakimoApp: App {
  @FocusedValue(\.zoomActions) private var zoomActions
  @FocusedValue(\.pageActions) private var pageActions
  @FocusedValue(\.selectionActions) private var selectionActions
  @FocusedValue(\.textActions) private var textActions
  @FocusedValue(\.navigationActions) private var navigationActions
  @FocusedValue(\.exportActions) private var exportActions
  @FocusedValue(\.imageActions) private var imageActions
  @FocusedValue(\.pluginTarget) private var pluginTarget
  @State private var plugins: PluginHost = {
    let host = PluginHost()
    host.loadInstalled()
    return host
  }()
  @FocusedValue(\.toolbarActions) private var toolbarActions
  @Bindable private var toolbarLayout = ToolbarLayoutStore.shared

  var body: some Scene {
    // SwiftUI backs each document with an `NSDocument`, which brings the Open Recent menu,
    // autosave in place, Revert To > Browse All Versions and recovery of unsaved documents.
    DocumentGroup(newDocument: { KakimoDocument() }) { file in
      DocumentView(document: file.document.model)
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
      CommandGroup(after: .newItem) {
        Button("Insert Image…") { imageActions?.insert() }
          .keyboardShortcut("i", modifiers: [.command, .shift])
          .disabled(imageActions == nil)
        Button("Screenshot of Area…") { imageActions?.screenshot() }
          .keyboardShortcut("5", modifiers: [.command, .shift, .option])
          .disabled(imageActions == nil)
      }
      CommandGroup(after: .pasteboard) {
        Button("Link…") { imageActions?.editLink?() }
          .keyboardShortcut("k", modifiers: .command)
          .disabled(imageActions?.editLink == nil)
      }
      CommandGroup(after: .importExport) {
        Button("Export as PDF…") { exportActions?.exportPDF() }
          .keyboardShortcut("e", modifiers: [.command, .shift])
          .disabled(exportActions == nil)
        Button("Export as PNG…") { exportActions?.exportPNG() }
          .disabled(exportActions == nil)
        Button("Export as SVG…") { exportActions?.exportSVG() }
          .disabled(exportActions == nil)
      }
      CommandGroup(replacing: .printItem) {
        Button("Print…") { exportActions?.printDocument() }
          .keyboardShortcut("p", modifiers: .command)
          .disabled(exportActions == nil)
      }
      CommandGroup(after: .pasteboard) {
        Button("Duplicate") { selectionActions?.duplicate() }
          .keyboardShortcut("d", modifiers: .command)
          .disabled(!(selectionActions?.hasSelection ?? false))
        Divider()
        Button("Copy Selected Text") { textActions?.copy() }
          .keyboardShortcut("c", modifiers: [.command, .shift])
          .disabled(!(textActions?.hasSelection ?? false))
        Button("Highlight Selected Text") { textActions?.highlight() }
          .keyboardShortcut("h", modifiers: [.command, .shift])
          .disabled(!(textActions?.hasSelection ?? false))
      }
      CommandMenu("Arrange") {
        ArrangeCommands(actions: selectionActions)
      }
      // Grouped because a commands builder takes at most ten entries.
      Group {
        CommandMenu("Plugins") {
          PluginCommands(host: plugins, target: pluginTarget)
        }
        CommandMenu("Go") {
          Button("Back") { navigationActions?.back() }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!(navigationActions?.canGoBack ?? false))
        }
      }
      CommandGroup(after: .textEditing) {
        Button("Find in PDF…") { navigationActions?.find() }
          .keyboardShortcut("f", modifiers: .command)
          .disabled(!(navigationActions?.hasPDF ?? false))
      }
      CommandGroup(after: .toolbar) {
        Button("Customize Toolbar…") { toolbarActions?.customize() }
          .disabled(toolbarActions == nil)
        Toggle("Show Floating Toolbox", isOn: $toolbarLayout.layout.showsToolbox)
        Divider()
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
