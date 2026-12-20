import Foundation
import KakimoKit
import Testing

@testable import Kakimo

@MainActor
struct ToolbarLayoutStoreTests {
  private func defaults() throws -> UserDefaults {
    let name = "ToolbarLayoutStoreTests-\(UUID().uuidString)"
    return try #require(UserDefaults(suiteName: name))
  }

  @Test func layoutAndToolboxPlaceSurviveARelaunch() throws {
    let defaults = try defaults()
    let store = ToolbarLayoutStore(defaults: defaults)
    store.layout.setShown(.layers, false)
    store.layout.showsToolbox = true
    store.layout.toolboxPlacement = ToolboxPlacement(x: 0.6, y: 0.4)

    let reopened = ToolbarLayoutStore(defaults: defaults)
    #expect(!reopened.layout.controls.contains(.layers))
    #expect(reopened.layout.showsToolbox)
    #expect(reopened.layout.toolboxPlacement == ToolboxPlacement(x: 0.6, y: 0.4))
  }

  @Test func unreadableDataFallsBackToTheDefaultToolbar() throws {
    let defaults = try defaults()
    defaults.set(Data("nope".utf8), forKey: "toolbarLayout")
    #expect(ToolbarLayoutStore(defaults: defaults).layout == ToolbarLayout())
  }
}
