import Foundation
import KakimoKit
import Observation

/// The general preferences, saved in the user defaults as they change.
@MainActor
@Observable
final class GeneralSettingsStore {
  /// The store the Settings window edits and the document windows read.
  static let shared = GeneralSettingsStore()

  private static let key = "generalSettings"

  /// The current preferences; every change is saved.
  var settings: GeneralSettings {
    didSet {
      if let data = try? JSONEncoder().encode(settings) {
        defaults.set(data, forKey: Self.key)
      }
    }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    // Unreadable data falls back to the defaults rather than blocking the app.
    settings =
      defaults.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode(GeneralSettings.self, from: $0) } ?? GeneralSettings()
  }
}

/// The editable color palette, saved in the user defaults as it changes.
@MainActor
@Observable
final class PaletteStore {
  /// The store the Settings window edits and the toolbar reads.
  static let shared = PaletteStore()

  private static let key = "colorPalette"

  /// The palette; every change is saved. It is never empty.
  var swatches: [ColorPalette.Swatch] {
    didSet {
      if swatches.isEmpty { swatches = ColorPalette.defaults }
      if let data = try? JSONEncoder().encode(swatches) {
        defaults.set(data, forKey: Self.key)
      }
    }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let saved = defaults.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode([ColorPalette.Swatch].self, from: $0) }
    swatches = saved.flatMap { $0.isEmpty ? nil : $0 } ?? ColorPalette.defaults
  }
}
