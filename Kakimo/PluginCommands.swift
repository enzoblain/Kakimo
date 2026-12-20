import AppKit
import KakimoKit
import SwiftUI

/// What a plugin command edits: the focused window's document and the page shown in it.
struct PluginTarget {
  /// The focused window's document.
  var document: KakimoKit.Document
  /// The index of the page the user is on.
  var currentPage: Int
}

private struct PluginTargetKey: FocusedValueKey {
  typealias Value = PluginTarget
}

extension FocusedValues {
  /// The focused window's plugin target, `nil` when no document is focused.
  var pluginTarget: PluginTarget? {
    get { self[PluginTargetKey.self] }
    set { self[PluginTargetKey.self] = newValue }
  }
}

extension PluginHost {
  /// Where the user installs plugins: `Kakimo/Plugins` in the app's Application Support
  /// folder, which the sandbox puts in the app's container,
  /// `~/Library/Containers/io.github.enzoblain.Kakimo/Data/Library/Application Support`.
  static var userPluginsFolder: URL {
    URL.applicationSupportDirectory.appending(path: "Kakimo/Plugins", directoryHint: .isDirectory)
  }

  /// Loads the bundled sample plugin, then the user's plugins.
  func loadInstalled() {
    load(from: [Self.bundledPluginsFolder, Self.userPluginsFolder].compactMap(\.self))
  }
}

/// The Plugins menu: one item per plugin command, then plugin management.
struct PluginCommands: View {
  let host: PluginHost
  let target: PluginTarget?

  var body: some View {
    if host.commands.isEmpty {
      Button("No Plugin Commands") {}
        .disabled(true)
    }
    ForEach(host.commands) { command in
      Button(command.title) { run(command) }
        .disabled(target == nil)
    }
    if !failures.isEmpty {
      Divider()
      Button("\(failures.count) Plugins Could Not Be Loaded…") { reportFailures() }
    }
    Divider()
    Button("Reload Plugins") {
      host.loadInstalled()
      reportFailures()
    }
    Button("Show Plugins Folder") {
      let folder = PluginHost.userPluginsFolder
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      NSWorkspace.shared.activateFileViewerSelecting([folder])
    }
  }

  private func run(_ command: PluginCommand) {
    guard let target else { return }
    do {
      try host.run(command, on: target.document, currentPage: target.currentPage)
    } catch {
      show(
        message: String(localized: "The plugin command could not finish."),
        details: error.localizedDescription + "\n\n"
          + String(localized: "Any change it made before failing can be undone.")
      )
    }
  }

  /// Why each plugin that did not load failed, one line per plugin.
  private var failures: [String] {
    host.plugins.compactMap { plugin in
      plugin.failure.map { "\(plugin.manifest?.name ?? plugin.folder.lastPathComponent): \($0)" }
    }
  }

  /// Tells the user which plugins did not load and why.
  private func reportFailures() {
    guard !failures.isEmpty else { return }
    show(
      message: failures.count == 1
        ? String(localized: "A plugin could not be loaded.")
        : String(localized: "Some plugins could not be loaded."),
      details: failures.joined(separator: "\n") + "\n\n"
        + String(localized: "Fix the plugin, then choose Reload Plugins."))
  }

  /// Shows an alert, attached to the focused window when there is one.
  private func show(message: String, details: String) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = message
    alert.informativeText = details
    if let window = NSApp.keyWindow {
      alert.beginSheetModal(for: window)
    } else {
      alert.runModal()
    }
  }
}
