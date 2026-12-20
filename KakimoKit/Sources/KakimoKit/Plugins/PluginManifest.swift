import Foundation

/// What a plugin says about itself, read from the `plugin.json` file at the root of its folder.
///
/// Only `id` and `name` are required; see `docs/plugins.md` for the file's format.
public struct PluginManifest: Decodable, Hashable, Sendable {
  /// A stable identifier, unique among installed plugins, such as `com.example.date-stamp`.
  public let id: String
  /// The name shown to the user.
  public let name: String
  /// The plugin's own version, shown to the user; not interpreted.
  public let version: String
  /// What the plugin does, in one sentence.
  public let summary: String
  /// The script to run, relative to the plugin's folder.
  public let main: String

  /// The name of the file that holds a plugin's manifest.
  public static let fileName = "plugin.json"

  private enum CodingKeys: String, CodingKey {
    case id, name, version, main
    case summary = "description"
  }

  /// Creates a manifest.
  ///
  /// - Parameters:
  ///   - id: A stable identifier, unique among installed plugins.
  ///   - name: The name shown to the user.
  ///   - version: The plugin's own version.
  ///   - summary: What the plugin does, in one sentence.
  ///   - main: The script to run, relative to the plugin's folder.
  public init(
    id: String, name: String, version: String = "", summary: String = "", main: String = "main.js"
  ) {
    self.id = id
    self.name = name
    self.version = version
    self.summary = summary
    self.main = main
  }

  /// Decodes a manifest, filling in the optional fields.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      id: try container.decode(String.self, forKey: .id),
      name: try container.decode(String.self, forKey: .name),
      version: try container.decodeIfPresent(String.self, forKey: .version) ?? "",
      summary: try container.decodeIfPresent(String.self, forKey: .summary) ?? "",
      main: try container.decodeIfPresent(String.self, forKey: .main) ?? "main.js")
  }
}
