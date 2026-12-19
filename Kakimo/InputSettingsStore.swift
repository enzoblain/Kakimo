import Foundation
import KakimoKit
import Observation

/// The input preferences, saved in the user defaults as they change.
@MainActor
@Observable
final class InputSettingsStore {
  /// The store the Settings window edits and the drawing views read.
  static let shared = InputSettingsStore()

  private static let key = "inputSettings"

  /// The current preferences; every change is saved.
  var settings: InputSettings {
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
      .flatMap { try? JSONDecoder().decode(InputSettings.self, from: $0) } ?? InputSettings()
  }
}
