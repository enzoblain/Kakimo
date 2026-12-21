import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct PluginHostTests {
  /// Writes plugins into a fresh temporary folder, each a manifest and a script by folder name.
  private func folder(_ plugins: [String: (manifest: String, script: String)]) throws -> URL {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    for (name, plugin) in plugins {
      let folder = root.appending(path: name)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try plugin.manifest.write(
        to: folder.appending(path: "plugin.json"), atomically: true, encoding: .utf8)
      try plugin.script.write(
        to: folder.appending(path: "main.js"), atomically: true, encoding: .utf8)
    }
    return root
  }

  private func manifest(_ id: String) -> String {
    #"{"id": "\#(id)", "name": "Test \#(id)"}"#
  }

  private func host(_ script: String) throws -> PluginHost {
    let host = PluginHost()
    host.load(from: [try folder(["test": (manifest("test"), script)])])
    return host
  }

  @Test func sampleCommandsEditTheCurrentPageAsOneUndoStep() throws {
    let host = PluginHost()
    host.load(from: [try #require(PluginHost.bundledPluginsFolder)])
    #expect(host.plugins.map(\.failure) == [nil])
    #expect(host.commands.map(\.title) == ["Insert Date", "Frame Page"])

    let undoManager = UndoManager()
    undoManager.groupsByEvent = false
    let document = Document(pages: [Page(), Page()], undoManager: undoManager)
    try host.run(host.commands[0], on: document, currentPage: 1)
    try host.run(host.commands[1], on: document, currentPage: 1)

    let page = document.pages[1]
    #expect(document.pages[0].textBoxes.isEmpty)
    #expect(page.textBoxes.count == 1)
    #expect(page.textBoxes[0].text.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil)
    #expect(page.strokes.count == 1)
    #expect(page.strokes[0].points.count == 5)
    #expect(undoManager.undoActionName == "Frame Page")
    undoManager.undo()
    #expect(page.strokes.isEmpty)
    #expect(page.textBoxes.count == 1)
  }

  @Test func onlyBundledCommandsAreTranslated() throws {
    let bundled = PluginHost()
    bundled.load(from: [try #require(PluginHost.bundledPluginsFolder)])
    #expect(!bundled.commands.isEmpty && bundled.commands.allSatisfy { $0.isBundled })
    // A user's copy of the sample, under the same identifier, is not shipped with Kakimo.
    let copy = try host(
      #"kakimo.registerCommand({ id: "date", title: "Insert Date", run() {} });"#)
    #expect(copy.commands.map(\.isBundled) == [false])
    #expect(copy.commands[0].localizedTitle == "Insert Date")
  }

  @Test func apiReadsAndEditsTheDocument() throws {
    let host = try host(
      """
      kakimo.registerCommand({ id: "go", title: "Go", run() {
        const index = kakimo.addPage();
        kakimo.log(kakimo.pageCount() + " " + index + " " + kakimo.pageSize(0).width);
        kakimo.addText(index, { text: "Hi", x: 10, y: 20, size: 18, bold: true, color: [1, 0, 0, 1] });
        kakimo.addStroke(index, { points: [{ x: 0, y: 0, pressure: 0.5 }, { x: 5, y: 5 }],
          width: 3, polyline: false });
      }});
      """)
    let document = Document()
    try host.run(host.commands[0], on: document, currentPage: 0)
    #expect(host.commands[0].id == "test.go")
    #expect(host.log == ["[test] 2 1 \(PageSize.a4.width)"])
    let page = document.pages[1]
    let box = try #require(page.textBoxes.first)
    #expect(box.text == "Hi" && box.x == 10 && box.y == 20 && box.size == 18 && box.isBold)
    #expect(box.color == [1, 0, 0, 1])
    let stroke = try #require(page.strokes.first)
    #expect(stroke.pen.width == 3 && !stroke.isPolyline)
    #expect(stroke.points.map(\.pressure) == [0.5, 1])
  }

  @Test func invalidCallsFailTheCommandWithAMessage() throws {
    let host = try host(
      """
      kakimo.registerCommand({ id: "bad-page", title: "Bad Page", run() {
        kakimo.addText(7, { text: "x", x: 0, y: 0 }); } });
      kakimo.registerCommand({ id: "bad-color", title: "Bad Color", run() {
        kakimo.addStroke(0, { points: [{ x: 0, y: 0 }], color: "red" }); } });
      kakimo.registerCommand({ id: "throws", title: "Throws", run() { throw new Error("boom"); } });
      """)
    let document = Document()
    for command in host.commands {
      #expect(throws: PluginError.self) {
        try host.run(command, on: document, currentPage: 0)
      }
    }
    #expect(document.pages[0].strokes.isEmpty && document.pages[0].textBoxes.isEmpty)
    #expect(throws: PluginError.scriptFailed(command: "Throws", message: "Error: boom")) {
      try host.run(host.commands[2], on: document, currentPage: 0)
    }
  }

  @Test func documentIsOutOfReachOutsideACommand() throws {
    let host = try host("kakimo.pageCount();")
    let failure = try #require(host.plugins.first?.failure)
    #expect(failure.contains("only be read or edited while a command runs"))
    #expect(host.commands.isEmpty)
  }

  @Test func brokenPluginsAreReportedAndSkipped() throws {
    let root = try folder([
      "a": (manifest("good"), #"kakimo.registerCommand({ id: "c", title: "C", run() {} });"#),
      "b": ("{ not json", ""),
      "c": (manifest("syntax"), "kakimo.registerCommand({"),
      "d": (manifest("good"), ""),
      "e": (manifest("half"), #"kakimo.registerCommand({ id: "c", title: "C", run() {} }); x.y;"#),
    ])
    let host = PluginHost()
    host.load(from: [root, root.appending(path: "missing")])
    #expect(host.plugins.count == 5)
    #expect(host.plugins.map { $0.failure == nil } == [true, false, false, false, false])
    #expect(host.commands.map(\.id) == ["good.c"])
    #expect(throws: PluginError.unknownCommand("half.c")) {
      try host.run(
        PluginCommand(id: "half.c", title: "C", pluginID: "half"), on: Document(), currentPage: 0)
    }
  }

  @Test func failingPluginKeepsCommandsOfAPluginWithALongerIdentifier() throws {
    let root = try folder([
      "a": (
        manifest("com.example.tools"),
        #"kakimo.registerCommand({ id: "c", title: "C", run() {} });"#
      ),
      "b": (
        manifest("com.example"), #"kakimo.registerCommand({ id: "d", title: "D", run() {} }); x.y;"#
      ),
      "c": (manifest("dotted"), #"kakimo.registerCommand({ id: "e.f", title: "E", run() {} });"#),
    ])
    let host = PluginHost()
    host.load(from: [root])
    #expect(host.plugins.map { $0.failure == nil } == [true, false, false])
    #expect(host.plugins[2].failure?.contains("cannot contain a period") == true)
    #expect(host.commands.map(\.id) == ["com.example.tools.c"])
    try host.run(host.commands[0], on: Document(), currentPage: 0)
  }

  @Test func manifestFillsOptionalFields() throws {
    let manifest = try JSONDecoder().decode(
      PluginManifest.self, from: Data(#"{"id": "x", "name": "X"}"#.utf8))
    #expect(manifest == PluginManifest(id: "x", name: "X"))
    #expect(manifest.main == "main.js")
  }
}
