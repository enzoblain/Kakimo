import AppKit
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

  @Test func shiftedSymbolIsRecordedAsItsBaseKey() throws {
    // Key code 23 is the 5 key on a US layout, where Shift makes the characters "%"; the
    // base key depends on the layout, so only the shifted character is ruled out.
    let event = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.shift, .option, .command],
        timestamp: 0, windowNumber: 0, context: nil, characters: "%",
        charactersIgnoringModifiers: "%", isARepeat: false, keyCode: 23))
    let shortcut = try #require(KeyShortcut(event: event))
    #expect(shortcut.key != "%")
    #expect(shortcut.key == event.characters(byApplyingModifiers: []))
  }
}
