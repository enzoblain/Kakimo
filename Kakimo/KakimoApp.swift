import KakimoKit
import SwiftUI

/// The application entry point.
@main
struct KakimoApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @FocusedValue(\.zoomActions) private var zoomActions
  @FocusedValue(\.pageActions) private var pageActions
  @FocusedValue(\.layerActions) private var layerActions
  @AppStorage(DisplayDefaults.nightMode) private var nightMode = false
  @FocusedValue(\.layoutActions) private var layoutActions
  @FocusedValue(\.presentationActions) private var presentationActions
  @FocusedValue(\.selectionActions) private var selectionActions
  @FocusedValue(\.textActions) private var textActions
  @FocusedValue(\.navigationActions) private var navigationActions
  @FocusedValue(\.toolActions) private var toolActions
  @FocusedValue(\.exportActions) private var exportActions
  @FocusedValue(\.imageActions) private var imageActions
  @FocusedValue(\.pluginTarget) private var pluginTarget
  @State private var plugins: PluginHost = {
    let host = PluginHost()
    host.loadInstalled()
    return host
  }()
  @FocusedValue(\.toolbarActions) private var toolbarActions
  @FocusedBinding(\.showsThumbnails) private var showsThumbnails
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
          .shortcut(.newPage)
          .disabled(pageActions == nil)
        Button("New Page Before") { pageActions?.addBefore() }
          .disabled(pageActions == nil)
        Button("New Page at End") { pageActions?.addAtEnd() }
          .disabled(pageActions == nil)
        Button("Duplicate Page") { pageActions?.duplicate() }
          .disabled(pageActions == nil)
        Button("Append PDF Pages…") { pageActions?.appendPDF() }
          .disabled(pageActions == nil)
        Button("Delete Page") { pageActions?.delete() }
          .shortcut(.deletePage)
          .disabled(!(pageActions?.canDelete ?? false))
        Divider()
        Button("Move Page Up") { pageActions?.moveUp() }
          .shortcut(.movePageUp)
          .disabled(!(pageActions?.canMoveUp ?? false))
        Button("Move Page Down") { pageActions?.moveDown() }
          .shortcut(.movePageDown)
          .disabled(!(pageActions?.canMoveDown ?? false))
        Divider()
        PaperCommands(actions: pageActions)
        Divider()
        TemplateCommands(actions: pageActions)
      }
      CommandGroup(after: .newItem) {
        Button("Insert Image…") { imageActions?.insert() }
          .shortcut(.insertImage)
          .disabled(imageActions == nil)
        Button("Screenshot of Area…") { imageActions?.screenshot() }
          .shortcut(.screenshot)
          .disabled(imageActions == nil)
      }
      CommandGroup(after: .pasteboard) {
        Button("Link…") { imageActions?.editLink?() }
          .shortcut(.editLink)
      }
      CommandGroup(after: .importExport) {
        Button("Export as PDF…") { exportActions?.exportPDF() }
          .shortcut(.exportPDF)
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
          .shortcut(.duplicate)
          .disabled(!(selectionActions?.hasSelection ?? false))
        Divider()
        Button("Copy Selected Text") { textActions?.copy() }
          .shortcut(.copyText)
          .disabled(!(textActions?.hasSelection ?? false))
        Button("Highlight Selected Text") { textActions?.mark(.highlight) }
          .shortcut(.highlightText)
          .disabled(!(textActions?.hasSelection ?? false))
        Button("Underline Selected Text") { textActions?.mark(.underline) }
          .shortcut(.underlineText)
          .disabled(!(textActions?.hasSelection ?? false))
        Button("Strike Through Selected Text") { textActions?.mark(.strikethrough) }
          .shortcut(.strikethroughText)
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
        CommandMenu("Layer") {
          LayerCommands(actions: layerActions)
        }
        CommandMenu("Tools") {
          ToolCommands(actions: toolActions)
        }
        CommandGroup(replacing: .help) {
          HelpCommands()
        }
        CommandMenu("Go") {
          Button("Previous Page") { navigationActions?.previousPage() }
            .shortcut(.previousPage)
            .disabled(!(navigationActions?.canGoPrevious ?? false))
          Button("Next Page") { navigationActions?.nextPage() }
            .shortcut(.nextPage)
            .disabled(!(navigationActions?.canGoNext ?? false))
          Button("First Page") { navigationActions?.firstPage() }
            .shortcut(.firstPage)
            .disabled(!(navigationActions?.canGoPrevious ?? false))
          Button("Last Page") { navigationActions?.lastPage() }
            .shortcut(.lastPage)
            .disabled(!(navigationActions?.canGoNext ?? false))
          Button("Go to Page…") { navigationActions?.goToPage() }
            .shortcut(.goToPage)
            .disabled(navigationActions == nil)
          Divider()
          Button("Back") { navigationActions?.back() }
            .shortcut(.back)
            .disabled(!(navigationActions?.canGoBack ?? false))
          Button("Forward") { navigationActions?.forward() }
            .shortcut(.forward)
            .disabled(!(navigationActions?.canGoForward ?? false))
          Divider()
          Button("Next Annotated Page") { navigationActions?.nextAnnotatedPage() }
            .shortcut(.nextAnnotatedPage)
            .disabled(!(navigationActions?.canGoNextAnnotated ?? false))
          Button("Previous Annotated Page") { navigationActions?.previousAnnotatedPage() }
            .shortcut(.previousAnnotatedPage)
            .disabled(!(navigationActions?.canGoPreviousAnnotated ?? false))
        }
      }
      CommandGroup(after: .textEditing) {
        Button("Find in PDF…") { navigationActions?.find() }
          .shortcut(.find)
          .disabled(!(navigationActions?.hasPDF ?? false))
        // ⌘G and ⇧⌘G are the Find submenu's own keys, so they are not configurable.
        Button("Find Next") { navigationActions?.findNext() }
          .keyboardShortcut("g", modifiers: .command)
          .disabled(!(navigationActions?.hasHits ?? false))
        Button("Find Previous") { navigationActions?.findPrevious() }
          .keyboardShortcut("g", modifiers: [.command, .shift])
          .disabled(!(navigationActions?.hasHits ?? false))
      }
      CommandGroup(after: .toolbar) {
        Button("Customize Toolbar…") { toolbarActions?.customize() }
          .disabled(toolbarActions == nil)
        Toggle("Show Floating Toolbox", isOn: $toolbarLayout.layout.showsToolbox)
        Toggle(
          "Thumbnails",
          isOn: Binding(get: { showsThumbnails ?? false }, set: { showsThumbnails = $0 })
        )
        .shortcut(.thumbnails)
        .disabled(showsThumbnails == nil)
        Divider()
        Button("Zoom In") { zoomActions?.zoomIn() }
          .shortcut(.zoomIn)
          .disabled(zoomActions == nil)
        Button("Zoom Out") { zoomActions?.zoomOut() }
          .shortcut(.zoomOut)
          .disabled(zoomActions == nil)
        Button("Actual Size") { zoomActions?.actualSize() }
          .shortcut(.actualSize)
          .disabled(zoomActions == nil)
        Button("Fit Width") { zoomActions?.fitWidth() }
          .disabled(zoomActions == nil)
        Button("Zoom to Fit") { zoomActions?.fit() }
          .shortcut(.zoomToFit)
          .disabled(zoomActions == nil)
        Divider()
        Toggle("Night Mode", isOn: $nightMode)
          .shortcut(.nightMode)
        LayoutCommands(actions: layoutActions)
        Divider()
        Button(
          presentationActions?.isPresenting == true ? "End Presentation" : "Start Presentation"
        ) {
          presentationActions?.toggle()
        }
        .shortcut(.presentation)
        .disabled(presentationActions == nil)
      }
    }

    Settings {
      SettingsView()
    }
  }
}

/// Turns off mouse event coalescing, and reopens the most recent document at launch when the
/// General setting asks for it.
final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    // AppKit merges the drag and tablet events waiting in the queue into the latest one, so a
    // stroke drawn while the main thread is busy loses its intermediate points and comes out
    // as a straight line. Every sample must reach the stroke, as in Xournal++, which turns off
    // GTK's event compression for the same reason. Set here, not earlier: finishing the launch
    // turns coalescing back on.
    NSEvent.isMouseCoalescingEnabled = false
    // After restoration had its say: only a launch left with nothing but a new, untitled
    // document is replaced.
    DispatchQueue.main.async {
      MainActor.assumeIsolated {
        guard GeneralSettingsStore.shared.settings.reopensLastDocument else { return }
        let controller = NSDocumentController.shared
        guard controller.documents.allSatisfy({ $0.fileURL == nil && !$0.isDocumentEdited }),
          let url = controller.recentDocumentURLs.first
        else { return }
        controller.openDocument(withContentsOf: url, display: true) { _, _, _ in
          for document in controller.documents where document.fileURL == nil {
            document.close()
          }
        }
      }
    }
  }
}
