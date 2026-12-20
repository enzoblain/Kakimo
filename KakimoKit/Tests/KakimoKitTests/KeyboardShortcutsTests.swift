import Foundation
import Testing

@testable import KakimoKit

@Suite struct KeyboardShortcutsTests {
  @Test func defaultsAreUnique() {
    var seen: Set<KeyShortcut> = []
    for command in ShortcutCommand.allCases {
      #expect(seen.insert(command.defaultShortcut).inserted)
      #expect(command.defaultShortcut.isValid)
      #expect(!KeyShortcut.reserved.contains(command.defaultShortcut))
    }
  }

  @Test func changedShortcutReplacesTheDefault() throws {
    var map = ShortcutMap()
    try map.set(KeyShortcut("j", [.command, .option]), for: .newPage)
    #expect(map.shortcut(for: .newPage) == KeyShortcut("j", [.command, .option]))
    #expect(map.isCustomized(.newPage))
  }

  @Test func takenShortcutIsReportedWithItsOwner() {
    var map = ShortcutMap()
    #expect(throws: ShortcutError.conflict(.find)) {
      try map.set(ShortcutCommand.find.defaultShortcut, for: .newPage)
    }
    #expect(map.shortcut(for: .newPage) == ShortcutCommand.newPage.defaultShortcut)
  }

  @Test func reservedAndInvalidShortcutsAreRefused() {
    var map = ShortcutMap()
    #expect(throws: ShortcutError.reserved) {
      try map.set(KeyShortcut("c", .command), for: .newPage)
    }
    #expect(throws: ShortcutError.invalid) {
      try map.set(KeyShortcut("a", []), for: .newPage)
    }
  }

  @Test func printAndStandardMenuShortcutsAreReserved() {
    var map = ShortcutMap()
    for shortcut in [
      KeyShortcut("p", .command), KeyShortcut("e", .command), KeyShortcut("j", .command),
      KeyShortcut("f", [.command, .control]),
    ] {
      #expect(throws: ShortcutError.reserved) { try map.set(shortcut, for: .zoomIn) }
    }
  }

  @Test func removedShortcutFreesTheCombination() throws {
    var map = ShortcutMap()
    map.remove(.find)
    #expect(map.shortcut(for: .find) == nil)
    try map.set(ShortcutCommand.find.defaultShortcut, for: .newPage)
    #expect(throws: ShortcutError.conflict(.newPage)) { try map.reset(.find) }
  }

  @Test func resetRestoresTheDefault() throws {
    var map = ShortcutMap()
    try map.set(KeyShortcut("j", .command), for: .zoomIn)
    try map.reset(.zoomIn)
    #expect(map == ShortcutMap())
  }

  @Test func mapSurvivesEncoding() throws {
    var map = ShortcutMap()
    try map.set(KeyShortcut("j", .command), for: .zoomIn)
    map.remove(.back)
    let decoded = try JSONDecoder().decode(ShortcutMap.self, from: JSONEncoder().encode(map))
    #expect(decoded == map)
  }

  @Test func displayUsesMenuSymbols() {
    #expect(KeyShortcut("n", [.command, .shift]).display == "⇧⌘N")
    #expect(KeyShortcut("upArrow", [.command, .option]).display == "⌥⌘↑")
  }
}
