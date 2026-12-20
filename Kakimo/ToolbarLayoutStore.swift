import Foundation
import KakimoKit
import Observation

/// The toolbar layout and toolbox place, saved in the user defaults as they change.
@MainActor
@Observable
final class ToolbarLayoutStore {
  /// The store the customization sheet edits and every document window reads.
  static let shared = ToolbarLayoutStore()

  private static let key = "toolbarLayout"

  /// The current layout; every change is saved.
  var layout: ToolbarLayout {
    didSet {
      if let data = try? JSONEncoder().encode(layout) {
        defaults.set(data, forKey: Self.key)
      }
    }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    // Unreadable data falls back to the default toolbar rather than blocking the app.
    layout =
      defaults.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode(ToolbarLayout.self, from: $0) } ?? ToolbarLayout()
  }
}
