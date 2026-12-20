import Foundation

/// Looks a user-facing sentence up in the host app's String Catalog.
///
/// The package carries no resources of its own: the app owns every translation, so a key missing
/// from its catalog (as in the package's own tests) comes back unchanged, in English.
///
/// - Parameter key: The English text, which is also the catalog key.
/// - Returns: The text in the user's language.
func localized(_ key: String) -> String {
  Bundle.main.localizedString(forKey: key, value: key, table: nil)
}
