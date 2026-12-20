import Foundation
import Observation

/// The user's page templates, saved to a JSON file so they survive relaunches.
///
/// The list holds the templates the user saved plus the one used for new documents and new
/// pages, which is ``PageTemplate/blank`` until the user chooses another.
@MainActor @Observable
public final class PageTemplateStore {
  /// The saved templates, in the order they were added.
  public private(set) var templates: [PageTemplate]

  /// The identity of the default template, `nil` for ``PageTemplate/blank``.
  public private(set) var defaultID: PageTemplate.ID?

  /// The template for new documents and new pages: the chosen default if it still exists.
  public var defaultTemplate: PageTemplate {
    templates.first { $0.id == defaultID } ?? .blank
  }

  @ObservationIgnored private let url: URL

  private struct Stored: Codable {
    var templates: [PageTemplate]
    var defaultID: UUID?
  }

  /// Opens the store at a file, loading what it holds. A missing or unreadable file gives an
  /// empty store; the next change replaces it.
  ///
  /// - Parameter url: The JSON file.
  public init(url: URL) {
    self.url = url
    let stored = (try? Data(contentsOf: url)).flatMap {
      try? JSONDecoder().decode(Stored.self, from: $0)
    }
    templates = stored?.templates ?? []
    defaultID = stored?.defaultID
  }

  /// The store of the app, in Application Support.
  public static func standard() -> PageTemplateStore {
    let base =
      FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return PageTemplateStore(
      url: base.appendingPathComponent("Kakimo", isDirectory: true)
        .appendingPathComponent("PageTemplates.json"))
  }

  /// Saves a template, replacing the one with the same identity.
  ///
  /// - Parameter template: The template to save.
  /// - Throws: If the file cannot be written; the in-memory list is then unchanged.
  public func save(_ template: PageTemplate) throws {
    var new = templates
    if let index = new.firstIndex(where: { $0.id == template.id }) {
      new[index] = template
    } else {
      new.append(template)
    }
    try persist(templates: new, defaultID: defaultID)
  }

  /// Deletes a template. If it was the default, new pages go back to blank.
  ///
  /// - Parameter id: The template's identity.
  /// - Throws: If the file cannot be written.
  public func delete(_ id: PageTemplate.ID) throws {
    try persist(
      templates: templates.filter { $0.id != id },
      defaultID: defaultID == id ? nil : defaultID)
  }

  /// Chooses the template for new documents and pages.
  ///
  /// - Parameter id: A saved template's identity, or `nil` for blank.
  /// - Throws: If the file cannot be written.
  public func setDefault(_ id: PageTemplate.ID?) throws {
    try persist(
      templates: templates, defaultID: templates.contains { $0.id == id } ? id : nil)
  }

  private func persist(templates: [PageTemplate], defaultID: UUID?) throws {
    let data = try JSONEncoder().encode(Stored(templates: templates, defaultID: defaultID))
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url, options: .atomic)
    self.templates = templates
    self.defaultID = defaultID
  }
}
