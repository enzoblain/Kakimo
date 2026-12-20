import Foundation
import KakimoKit
import Testing

@testable import Kakimo

/// Loads plugins the way the app's Plugins menu does, from inside the built app, where the
/// sample plugin comes from the `KakimoKit` resource bundle copied into it.
@MainActor
struct PluginIntegrationTests {
  @Test func sampleCommandEditsTheDocumentFromTheAppBundle() throws {
    let host = PluginHost()
    host.loadInstalled()
    let sample = try #require(host.plugins.first { $0.manifest?.id == "app.kakimo.date-stamp" })
    #expect(sample.failure == nil)
    #expect(sample.folder.path.hasPrefix(Bundle.main.bundlePath))

    let command = try #require(host.commands.first { $0.title == "Frame Page" })
    let document = KakimoKit.Document()
    try host.run(command, on: document, currentPage: 0)
    #expect(document.pages[0].strokes.count == 1)
  }
}
