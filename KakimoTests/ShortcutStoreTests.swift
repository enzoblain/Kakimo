import Foundation
import KakimoKit
import Testing

@testable import Kakimo

/// The shortcut store keeps changes across launches.
@MainActor
struct ShortcutStoreTests {
  private func defaults() throws -> UserDefaults {
    try #require(UserDefaults(suiteName: "app.kakimo.tests.\(UUID().uuidString)"))
  }

  @Test func changedShortcutPersists() throws {
    let defaults = try defaults()
    let store = ShortcutStore(defaults: defaults)
    try store.map.set(KeyShortcut("j", [.command, .option]), for: .newPage)
    store.map.remove(.back)

    let reloaded = ShortcutStore(defaults: defaults)
    #expect(reloaded.map.shortcut(for: .newPage) == KeyShortcut("j", [.command, .option]))
    #expect(reloaded.map.shortcut(for: .back) == nil)
  }

  @Test func shortcutBecomesSwiftUIKeyAndModifiers() {
    let shortcut = KeyShortcut("upArrow", [.command, .option])
    #expect(shortcut.keyEquivalent == .upArrow)
    #expect(shortcut.eventModifiers == [.command, .option])
  }
}
