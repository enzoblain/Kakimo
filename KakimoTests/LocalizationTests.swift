import Foundation
import Testing

@testable import Kakimo

/// Checks that the app ships its French translation and that the strings the packages look up at
/// run time (undo names, formula errors) are in the catalog too.
struct LocalizationTests {
  private let french: Bundle = {
    let path = Bundle.main.path(forResource: "fr", ofType: "lproj")
    return Bundle(path: path ?? "") ?? .main
  }()

  private func fr(_ key: String) -> String {
    french.localizedString(forKey: key, value: "MISSING", table: nil)
  }

  @Test func menuAndDialogStringsAreTranslated() {
    #expect(fr("Zoom In") == "Zoom avant")
    #expect(fr("Save Page Setup as Template") == "Enregistrer la mise en page comme modèle")
  }

  @Test func stringsLookedUpByThePackageAreTranslated() {
    for key in [
      "Layer %lld", "Draw", "Add Page", "Type a formula to preview it.", "a { is not closed.",
    ] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }

  @Test func colorNamesAreTranslated() {
    for key in ["Black", "Light Green", "Cream", "Ruled with Margin", "Dash-Dot"] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }
}
