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
    #expect(fr("Selected Eraser") == "Gomme sélectionnée")
    #expect(fr("Select All") == "Tout sélectionner")
    #expect(fr("Move to Layer Above") == "Déplacer vers le calque au-dessus")
  }

  @Test func stringsLookedUpByThePackageAreTranslated() {
    for key in [
      "Layer %lld", "Page", "Draw", "Add Page", "Move to Layer", "Type a formula to preview it.",
      "a { is not closed.",
    ] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }

  @Test func toolAndNavigationStringsAreTranslated() {
    #expect(fr("Tools") == "Outils")
    #expect(fr("Next Page") == "Page suivante")
    for key in [
      "Previous Page", "First Page", "Last Page", "Go to Page…", "Image", "Fine", "Medium",
      "Thick", "Colors", "Widths", "Delete", "Cut", "%@ (%@)",
      "Enter a page number from 1 to %lld.", "Rename Layer…", "Keyboard Shortcuts",
      "Sidebar Position",
    ] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }

  @Test func colorNamesAreTranslated() {
    for key in ["Black", "Light Green", "Cream", "Ruled with Margin", "Dash-Dot"] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }

  @Test func pluginStringsAreTranslated() {
    for key in [
      "Plugins", "No Plugin Commands", "Reload Plugins", "Show Plugins Folder",
      "The plugin command could not finish.", "Any change it made before failing can be undone.",
      "A plugin could not be loaded.", "Some plugins could not be loaded.",
      "Fix the plugin, then choose Reload Plugins.",
      "The plugin command “%@” is not installed.", "“%@” failed: %@",
      "plugin.json is missing or invalid.", "Its script “%@” cannot be read.",
      "Another plugin already uses the identifier “%@”.", "JavaScript is unavailable.",
      "Its script threw: %@", "unknown error",
    ] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }

  @Test func stringsSeenUntranslatedAreTranslated() {
    #expect(fr("Append PDF Pages…") == "Ajouter les pages d’un PDF…")
    #expect(fr("%lld Rows") == "%lld lignes")
    #expect(fr("Page %lld of %lld") == "Page %lld sur %lld")
    for key in ["Insert Date", "Frame Page", "Mark Text", "Change Fill", "Change Line Style"] {
      #expect(fr(key) != "MISSING", "\(key) has no French translation")
    }
  }

  @Test func failedPluginCountAgreesInFrench() {
    let locale = Locale(identifier: "fr")
    func title(_ count: Int) -> String {
      String(
        localized: "\(count) Plugins Could Not Be Loaded…", bundle: french, locale: locale)
    }
    #expect(title(1) == "1 module n’a pas pu être chargé…")
    #expect(title(3) == "3 modules n’ont pas pu être chargés…")
  }
}
