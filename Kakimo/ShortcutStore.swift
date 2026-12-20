import AppKit
import Foundation
import KakimoKit
import Observation
import SwiftUI

/// The keyboard shortcuts, saved in the user defaults as they change.
@MainActor
@Observable
final class ShortcutStore {
  /// The store the Settings window edits and the menus read.
  static let shared = ShortcutStore()

  private static let key = "keyboardShortcuts"

  /// The current shortcuts; every change is saved.
  var map: ShortcutMap {
    didSet {
      if let data = try? JSONEncoder().encode(map) {
        defaults.set(data, forKey: Self.key)
      }
    }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    // Unreadable data falls back to the defaults rather than blocking the app.
    map =
      defaults.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode(ShortcutMap.self, from: $0) } ?? ShortcutMap()
  }
}

extension KeyShortcut {
  /// The SwiftUI key of the shortcut.
  var keyEquivalent: KeyEquivalent {
    switch key {
    case "upArrow": .upArrow
    case "downArrow": .downArrow
    case "leftArrow": .leftArrow
    case "rightArrow": .rightArrow
    case "delete": .delete
    default: KeyEquivalent(key.first ?? " ")
    }
  }

  /// The SwiftUI modifiers of the shortcut.
  var eventModifiers: EventModifiers {
    var result: EventModifiers = []
    if modifiers.contains(.command) { result.insert(.command) }
    if modifiers.contains(.shift) { result.insert(.shift) }
    if modifiers.contains(.option) { result.insert(.option) }
    if modifiers.contains(.control) { result.insert(.control) }
    return result
  }

  /// The shortcut a key press makes, `nil` for keys that cannot be shortcuts.
  init?(event: NSEvent) {
    var modifiers: Modifiers = []
    if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
    if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
    if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
    if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
    // Shift changes `charactersIgnoringModifiers` too (⇧5 gives "%"), but defaults and the
    // reserved list name the base key, so conflicts would be missed. Layouts that type digits
    // with Shift (AZERTY) still report the digit there, which is the key menus match.
    let shifted = event.charactersIgnoringModifiers
    let base = event.characters(byApplyingModifiers: [])
    let characters =
      shifted.flatMap { $0.count == 1 && $0.first?.isNumber == true ? $0 : nil } ?? base
    guard let characters, characters.count == 1,
      let scalar = characters.unicodeScalars.first
    else { return nil }
    let key: String
    switch Int(scalar.value) {
    case NSUpArrowFunctionKey: key = "upArrow"
    case NSDownArrowFunctionKey: key = "downArrow"
    case NSLeftArrowFunctionKey: key = "leftArrow"
    case NSRightArrowFunctionKey: key = "rightArrow"
    case NSDeleteCharacter, NSBackspaceCharacter: key = "delete"
    default: key = characters
    }
    self.init(key, modifiers)
  }
}

extension View {
  /// Gives a menu item the user's current shortcut for `command`, or none when removed.
  func shortcut(_ command: ShortcutCommand) -> some View {
    modifier(CommandShortcut(command: command))
  }
}

private struct CommandShortcut: ViewModifier {
  let command: ShortcutCommand

  func body(content: Content) -> some View {
    if let shortcut = ShortcutStore.shared.map.shortcut(for: command) {
      content.keyboardShortcut(shortcut.keyEquivalent, modifiers: shortcut.eventModifiers)
    } else {
      content
    }
  }
}

extension ShortcutCommand {
  /// The menu item name shown in Settings.
  var title: LocalizedStringResource {
    switch self {
    case .newPage: "New Page"
    case .deletePage: "Delete Page"
    case .movePageUp: "Move Page Up"
    case .movePageDown: "Move Page Down"
    case .addLayer: "Add Layer"
    case .deleteLayer: "Delete Layer"
    case .nextLayer: "Next Layer"
    case .previousLayer: "Previous Layer"
    case .mergeLayerDown: "Merge Layer Down"
    case .renameLayer: "Rename Layer…"
    case .insertImage: "Insert Image…"
    case .screenshot: "Screenshot of Area…"
    case .editLink: "Link…"
    case .exportPDF: "Export as PDF…"
    case .duplicate: "Duplicate"
    case .copyText: "Copy Selected Text"
    case .highlightText: "Highlight Selected Text"
    case .underlineText: "Underline Selected Text"
    case .strikethroughText: "Strike Through Selected Text"
    case .bringToFront: "Bring to Front"
    case .bringForward: "Bring Forward"
    case .sendBackward: "Send Backward"
    case .sendToBack: "Send to Back"
    case .back: "Back"
    case .forward: "Forward"
    case .nextAnnotatedPage: "Next Annotated Page"
    case .previousAnnotatedPage: "Previous Annotated Page"
    case .find: "Find in PDF…"
    case .zoomIn: "Zoom In"
    case .zoomOut: "Zoom Out"
    case .actualSize: "Actual Size"
    case .zoomToFit: "Zoom to Fit"
    case .thumbnails: "Thumbnails"
    case .nightMode: "Night Mode"
    case .presentation: "Start Presentation"
    case .previousPage: "Previous Page"
    case .nextPage: "Next Page"
    case .firstPage: "First Page"
    case .lastPage: "Last Page"
    case .goToPage: "Go to Page…"
    case .toolPen: "Pen"
    case .toolEraser: "Eraser"
    case .toolStrokeEraser: "Stroke Eraser"
    case .toolHighlighter: "Highlighter"
    case .toolWhiteout: "Whiteout"
    case .toolText: "Text"
    case .toolImage: "Image"
    case .toolFormula: "Formula"
    case .toolSelectObject: "Select Object"
    case .toolSelectRectangle: "Select Rectangle"
    case .toolSelectLasso: "Select Lasso"
    case .toolSelectText: "Select Text"
    case .toolVerticalSpace: "Vertical Space"
    case .toolHand: "Hand"
    case .toolLaser: "Laser Pointer"
    case .toolRecognizer: "Shape Recognition"
    case .toolRectangle: "Rectangle"
    case .toolEllipse: "Ellipse"
    case .toolArrow: "Arrow"
    case .toolDoubleArrow: "Double Arrow"
    case .toolAxes: "Axes"
    case .toolLine: "Line"
    case .toolSpline: "Spline"
    case .toolSetSquare: "Set Square"
    case .toolCompass: "Compass"
    case .defaultTool: "Default Tool"
    }
  }
}
