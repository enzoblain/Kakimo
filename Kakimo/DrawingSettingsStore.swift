import Foundation
import KakimoKit
import Observation

/// The drawing preferences and the style of each tool, saved in the user defaults as they
/// change.
@MainActor
@Observable
final class DrawingSettingsStore {
  /// The store the Settings window edits and the drawing views read.
  static let shared = DrawingSettingsStore()

  private static let settingsKey = "drawingSettings"
  private static let stylesKey = "toolStyles"
  private static let laserKey = "laserSettings"

  /// The current preferences; every change is saved.
  var settings: DrawingSettings {
    didSet {
      if let data = try? JSONEncoder().encode(settings) {
        defaults.set(data, forKey: Self.settingsKey)
      }
    }
  }

  /// The style of each tool that has one, by tool name; every change is saved so a tool keeps
  /// its color and size across launches and in new windows.
  var styles: [String: Pen] {
    didSet {
      if let data = try? JSONEncoder().encode(styles) {
        defaults.set(data, forKey: Self.stylesKey)
      }
    }
  }

  /// The laser pointer's variant, color, size and fade; every change is saved.
  var laser: LaserSettings {
    didSet {
      if let data = try? JSONEncoder().encode(laser) {
        defaults.set(data, forKey: Self.laserKey)
      }
    }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    // Unreadable data falls back to the defaults rather than blocking the app.
    settings =
      defaults.data(forKey: Self.settingsKey)
      .flatMap { try? JSONDecoder().decode(DrawingSettings.self, from: $0) } ?? DrawingSettings()
    laser =
      defaults.data(forKey: Self.laserKey)
      .flatMap { try? JSONDecoder().decode(LaserSettings.self, from: $0) } ?? LaserSettings()
    styles =
      defaults.data(forKey: Self.stylesKey)
      .flatMap { try? JSONDecoder().decode([String: Pen].self, from: $0) } ?? [:]
  }
}
