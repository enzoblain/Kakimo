import Foundation
import JavaScriptCore
import Observation

/// A menu command a plugin registered.
public struct PluginCommand: Identifiable, Hashable, Sendable {
  /// The plugin's identifier and the command's own, joined by a period; unique in a host.
  public let id: String
  /// The menu item's title, as the plugin wrote it.
  public let title: String
  /// The plugin that registered the command.
  public let pluginID: String

  /// Whether the command comes from a plugin shipped with Kakimo, loaded from
  /// ``PluginHost/bundledPluginsFolder``.
  public internal(set) var isBundled = false

  /// The title in the user's language for a plugin shipped with Kakimo, whose titles the app
  /// translates; as the plugin wrote it for any other, so a third-party title that happens to
  /// match one of the app's strings is never replaced.
  public var localizedTitle: String { isBundled ? localized(title) : title }
}

/// A plugin found on disk, loaded or not.
public struct PluginInfo: Identifiable, Hashable, Sendable {
  /// The plugin's identifier, or its folder's path when the manifest could not be read.
  public var id: String { manifest?.id ?? folder.path }
  /// The folder the plugin was loaded from.
  public let folder: URL
  /// What the plugin says about itself; `nil` when `plugin.json` is missing or invalid.
  public let manifest: PluginManifest?
  /// Why the plugin could not be loaded; `nil` when it was.
  public let failure: String?
}

/// Why running a plugin command failed.
public enum PluginError: Error, Equatable, LocalizedError {
  /// The command belongs to no plugin this host loaded.
  case unknownCommand(String)
  /// The script threw; the message is the JavaScript exception's.
  case scriptFailed(command: String, message: String)

  /// A sentence for the user, naming the command.
  public var errorDescription: String? {
    switch self {
    case .unknownCommand(let id):
      String(format: localized("The plugin command “%@” is not installed."), id)
    case .scriptFailed(let command, let message):
      String(format: localized("“%@” failed: %@"), command, message)
    }
  }
}

/// Loads JavaScript plugins and runs the commands they register against a document.
///
/// Each plugin runs in its own `JSContext`, with a global `kakimo` object as its only way out:
/// no file, network or process access. A command's edits are grouped into one undo step named
/// after it. The API is documented in `docs/plugins.md`.
@MainActor @Observable
public final class PluginHost {
  /// Every plugin folder found by the last ``load(from:)``, in load order, with failures.
  public private(set) var plugins: [PluginInfo] = []
  /// The commands of the loaded plugins, in registration order.
  public private(set) var commands: [PluginCommand] = []
  /// Lines plugins printed with `kakimo.log`, prefixed by the plugin's identifier.
  public private(set) var log: [String] = []

  @ObservationIgnored private var contexts: [String: JSContext] = [:]
  @ObservationIgnored private var handlers: [String: JSValue] = [:]

  /// The document and page a running command edits; `nil` between commands, so a plugin
  /// cannot edit a document outside the command the user chose.
  @ObservationIgnored private var target: (document: Document, page: Int)?

  /// Creates a host with no plugin loaded.
  public init() {}

  /// The folder of plugins shipped with Kakimo, holding the sample plugin.
  public static var bundledPluginsFolder: URL? {
    Bundle.module.url(forResource: "Plugins", withExtension: nil)
  }

  /// Replaces the loaded plugins with those found in some folders.
  ///
  /// Each subfolder holding a `plugin.json` is one plugin. A plugin whose manifest or script
  /// is broken, or whose identifier is already taken, is listed with its failure and skipped;
  /// the others still load.
  ///
  /// - Parameter folders: Folders of plugin folders, in priority order; missing ones are
  ///   ignored.
  public func load(from folders: [URL]) {
    plugins = []
    commands = []
    contexts = [:]
    handlers = [:]
    log = []
    let manager = FileManager.default
    for folder in folders {
      let children =
        (try? manager.contentsOfDirectory(
          at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
      for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
      where manager.fileExists(atPath: child.appending(path: PluginManifest.fileName).path) {
        plugins.append(loadPlugin(at: child))
      }
    }
  }

  /// Runs a command on a document, as one undo step.
  ///
  /// - Parameters:
  ///   - command: The command to run.
  ///   - document: The document it edits.
  ///   - page: The index of the page the user is on, which `kakimo.currentPage()` returns.
  /// - Throws: ``PluginError`` if the command is unknown or its script throws. Edits made
  ///   before the error stay, still as one undo step.
  public func run(_ command: PluginCommand, on document: Document, currentPage page: Int) throws {
    guard let handler = handlers[command.id], let context = contexts[command.pluginID] else {
      throw PluginError.unknownCommand(command.id)
    }
    let undoManager = document.undoManager
    undoManager?.beginUndoGrouping()
    target = (document, min(max(page, 0), document.pages.count - 1))
    context.exception = nil
    handler.call(withArguments: [])
    let exception = context.exception
    context.exception = nil
    target = nil
    undoManager?.setActionName(command.localizedTitle)
    undoManager?.endUndoGrouping()
    if let exception {
      throw PluginError.scriptFailed(command: command.localizedTitle, message: exception.toString())
    }
  }

  // MARK: Loading

  private func loadPlugin(at folder: URL) -> PluginInfo {
    let manifest: PluginManifest
    do {
      let data = try Data(contentsOf: folder.appending(path: PluginManifest.fileName))
      manifest = try JSONDecoder().decode(PluginManifest.self, from: data)
    } catch {
      return PluginInfo(
        folder: folder, manifest: nil, failure: localized("plugin.json is missing or invalid."))
    }
    func failed(_ reason: String) -> PluginInfo {
      PluginInfo(folder: folder, manifest: manifest, failure: reason)
    }
    guard contexts[manifest.id] == nil else {
      return failed(
        String(format: localized("Another plugin already uses the identifier “%@”."), manifest.id))
    }
    let scriptURL = folder.appending(path: manifest.main).standardizedFileURL
    guard scriptURL.path.hasPrefix(folder.standardizedFileURL.path + "/"),
      let script = try? String(contentsOf: scriptURL, encoding: .utf8)
    else {
      return failed(String(format: localized("Its script “%@” cannot be read."), manifest.main))
    }

    guard let context = JSContext(), let api = api(for: manifest.id, in: context) else {
      return failed(localized("JavaScript is unavailable."))
    }
    context.name = manifest.name
    context.setObject(api, forKeyedSubscript: "kakimo" as NSString)
    let registeredBefore = commands.count
    context.evaluateScript(script, withSourceURL: scriptURL)
    if let exception = context.exception {
      // Exactly the commands this script registered: a prefix match on identifiers would
      // also drop those of a plugin whose identifier extends this one.
      for command in commands[registeredBefore...] { handlers[command.id] = nil }
      commands.removeSubrange(registeredBefore...)
      return failed(
        String(
          format: localized("Its script threw: %@"),
          exception.toString() ?? localized("unknown error")))
    }
    contexts[manifest.id] = context
    // Bundled by where it was loaded from, not by its identifier, which any plugin may copy.
    if let bundled = Self.bundledPluginsFolder?.standardizedFileURL.path,
      folder.standardizedFileURL.path.hasPrefix(bundled + "/")
    {
      for index in commands.indices[registeredBefore...] { commands[index].isBundled = true }
    }
    return PluginInfo(folder: folder, manifest: manifest, failure: nil)
  }

  // MARK: API

  /// Builds the `kakimo` object a plugin's script sees.
  private func api(for pluginID: String, in context: JSContext) -> JSValue? {
    guard let api = JSValue(newObjectIn: context) else { return nil }
    func define(_ name: String, _ block: Any) {
      api.setObject(block, forKeyedSubscript: name as NSString)
    }

    let registerCommand: @convention(block) (JSValue) -> Void = { [weak self] options in
      MainActor.assumeIsolated { self?.register(options, for: pluginID) }
    }
    let log: @convention(block) (JSValue) -> Void = { [weak self] message in
      MainActor.assumeIsolated { self?.log.append("[\(pluginID)] \(message.toString() ?? "")") }
    }
    let pageCount: @convention(block) () -> Int = { [weak self] in
      MainActor.assumeIsolated { self?.editing()?.document.pages.count ?? 0 }
    }
    let currentPage: @convention(block) () -> Int = { [weak self] in
      MainActor.assumeIsolated { self?.editing()?.page ?? 0 }
    }
    let pageSize: @convention(block) (JSValue) -> [String: Double] = { [weak self] index in
      MainActor.assumeIsolated {
        guard let page = self?.page(at: index) else { return [:] }
        return ["width": page.size.width, "height": page.size.height]
      }
    }
    let addPage: @convention(block) () -> Int = { [weak self] in
      MainActor.assumeIsolated {
        guard let document = self?.editing()?.document else { return -1 }
        document.addPage()
        return document.pages.count - 1
      }
    }
    let addStroke: @convention(block) (JSValue, JSValue) -> Void = { [weak self] index, options in
      MainActor.assumeIsolated {
        guard let self, let page = self.page(at: index) else { return }
        if let stroke = self.stroke(from: options) { page.add(stroke) }
      }
    }
    let addText: @convention(block) (JSValue, JSValue) -> Void = { [weak self] index, options in
      MainActor.assumeIsolated {
        guard let self, let page = self.page(at: index) else { return }
        if let box = self.textBox(from: options) { page.add(box) }
      }
    }
    define("registerCommand", registerCommand)
    define("log", log)
    define("pageCount", pageCount)
    define("currentPage", currentPage)
    define("pageSize", pageSize)
    define("addPage", addPage)
    define("addStroke", addStroke)
    define("addText", addText)
    api.setObject(1, forKeyedSubscript: "apiVersion" as NSString)
    return api
  }

  private func register(_ options: JSValue, for pluginID: String) {
    guard let id = string(options, "id"), !id.isEmpty, let title = string(options, "title"),
      !title.isEmpty, let run = options.forProperty("run"),
      let function = options.context.globalObject.forProperty("Function"),
      run.isInstance(of: function)
    else {
      return fail("registerCommand needs an id, a title and a run function.")
    }
    // Without periods, `<plugin id>.<command id>` names one command of one plugin only.
    guard !id.contains(".") else {
      return fail("A command id cannot contain a period: “\(id)”.")
    }
    let command = PluginCommand(id: "\(pluginID).\(id)", title: title, pluginID: pluginID)
    guard handlers[command.id] == nil else {
      return fail("A command with the id “\(id)” is already registered.")
    }
    handlers[command.id] = run
    commands.append(command)
  }

  /// The running command's target, or `nil` after raising a JavaScript error.
  private func editing() -> (document: Document, page: Int)? {
    guard let target else {
      fail("The document can only be read or edited while a command runs.")
      return nil
    }
    return target
  }

  /// The page at a JavaScript index, or `nil` after raising a JavaScript error.
  private func page(at index: JSValue) -> Page? {
    guard let document = editing()?.document else { return nil }
    guard index.isNumber, let number = index.toNumber()?.intValue,
      document.pages.indices.contains(number)
    else {
      fail("There is no page at index \(index.toString() ?? "")."); return nil
    }
    return document.pages[number]
  }

  private func stroke(from options: JSValue) -> Stroke? {
    guard let list = options.forProperty("points"), list.isArray,
      let count = list.forProperty("length")?.toNumber()?.intValue, count > 0
    else {
      fail("addStroke needs a non-empty points array."); return nil
    }
    var points: [StrokePoint] = []
    for index in 0..<count {
      guard let point = list.atIndex(index), let x = number(point, "x"), let y = number(point, "y")
      else {
        fail("Each point needs numeric x and y."); return nil
      }
      points.append(StrokePoint(x: x, y: y, pressure: number(point, "pressure") ?? 1))
    }
    guard let color = colorComponents(options) else { return nil }
    let pen = Pen(color: color, width: number(options, "width") ?? Pen.standard.width)
    let polyline = options.forProperty("polyline").flatMap { $0.isBoolean ? $0.toBool() : nil }
    return Stroke(points: points, pen: pen, isPolyline: polyline ?? true)
  }

  private func textBox(from options: JSValue) -> TextBox? {
    guard let text = string(options, "text"), let x = number(options, "x"),
      let y = number(options, "y")
    else {
      fail("addText needs a text, an x and a y."); return nil
    }
    guard let color = colorComponents(options) else { return nil }
    return TextBox(
      text: text, x: x, y: y, width: number(options, "width") ?? TextBox.defaultWidth,
      size: number(options, "size") ?? 14, isBold: options.forProperty("bold")?.toBool() ?? false,
      color: color)
  }

  /// The `color` property as four components from 0 to 1, black when absent.
  private func colorComponents(_ options: JSValue) -> [Double]? {
    guard let value = options.forProperty("color"), !value.isUndefined else { return [0, 0, 0, 1] }
    let components = value.toArray()?.compactMap { ($0 as? NSNumber)?.doubleValue } ?? []
    guard value.isArray, components.count == 4, components.allSatisfy({ (0...1).contains($0) })
    else {
      fail("A color is an array of red, green, blue and alpha, each from 0 to 1."); return nil
    }
    return components
  }

  private func number(_ object: JSValue, _ key: String) -> Double? {
    guard let value = object.forProperty(key), value.isNumber, let number = value.toNumber()
    else { return nil }
    let double = number.doubleValue
    return double.isFinite ? double : nil
  }

  private func string(_ object: JSValue, _ key: String) -> String? {
    guard let value = object.forProperty(key), value.isString else { return nil }
    return value.toString()
  }

  /// Raises a JavaScript `Error` in the calling script, which stops it unless it catches it.
  private func fail(_ message: String) {
    guard let context = JSContext.current() else { return }
    context.exception = JSValue(newErrorFromMessage: message, in: context)
  }
}
