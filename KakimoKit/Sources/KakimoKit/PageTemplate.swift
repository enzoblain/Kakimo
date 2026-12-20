import Foundation

/// A named page setup: the size and the paper that new pages start with.
///
/// A template holds no ink. It is a value, so applying it to a page or a document copies it.
public struct PageTemplate: Hashable, Sendable, Identifiable, Codable {
  /// The template's identity, stable across launches.
  public let id: UUID
  /// The name shown to the user.
  public var name: String
  /// The page size.
  public var size: PageSize
  /// The paper.
  public var background: PageBackground

  /// Creates a template.
  ///
  /// - Parameters:
  ///   - id: The identity; a new one by default.
  ///   - name: The name shown to the user.
  ///   - size: The page size.
  ///   - background: The paper.
  public init(
    id: UUID = UUID(), name: String, size: PageSize = .a4,
    background: PageBackground = .plain
  ) {
    self.id = id
    self.name = name
    self.size = size
    self.background = background
  }

  /// The built-in template of a new document: A4 on plain white paper.
  public static let blank = PageTemplate(
    id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)), name: "Blank")

  // The stored form goes through the initializers, so a hand-edited file cannot bypass the
  // clamping of colors and spacing.
  private struct Stored: Codable {
    var id: UUID
    var name: String
    var width: Double
    var height: Double
    var style: PageBackground.Style
    var paperColor: [Double]
    var lineColor: [Double]
    var spacing: Double
  }

  /// Decodes a template, refusing sizes that are not positive and colors without four components.
  public init(from decoder: Decoder) throws {
    let stored = try Stored(from: decoder)
    guard stored.width > 0, stored.height > 0, stored.paperColor.count == 4,
      stored.lineColor.count == 4
    else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Invalid page template"))
    }
    self.init(
      id: stored.id, name: stored.name,
      size: PageSize(width: stored.width, height: stored.height),
      background: PageBackground(
        style: stored.style, paperColor: stored.paperColor, lineColor: stored.lineColor,
        spacing: stored.spacing))
  }

  /// Encodes the template.
  public func encode(to encoder: Encoder) throws {
    try Stored(
      id: id, name: name, width: size.width, height: size.height, style: background.style,
      paperColor: background.paperColor, lineColor: background.lineColor,
      spacing: background.spacing
    ).encode(to: encoder)
  }
}

extension Page {
  /// Creates an empty page with a template's size and paper.
  ///
  /// - Parameters:
  ///   - template: The page setup.
  ///   - undoManager: Where edits are recorded for undo.
  public convenience init(template: PageTemplate, undoManager: UndoManager? = nil) {
    self.init(size: template.size, background: template.background, undoManager: undoManager)
  }

  /// The page's current size and paper as a template.
  ///
  /// - Parameter name: The template's name.
  /// - Returns: A template with a new identity.
  public func template(named name: String) -> PageTemplate {
    PageTemplate(name: name, size: size, background: background)
  }

  /// Gives the page a template's size and paper, as two undo steps. The strokes are untouched.
  ///
  /// - Parameter template: The page setup to apply.
  public func apply(_ template: PageTemplate) {
    setSize(template.size)
    setBackground(template.background)
  }
}

extension Document {
  /// Creates a document whose first page follows a template.
  ///
  /// - Parameters:
  ///   - template: The page setup of the first page.
  ///   - undoManager: Where edits are recorded for undo.
  public convenience init(template: PageTemplate, undoManager: UndoManager? = nil) {
    self.init(pages: [Page(template: template)], undoManager: undoManager)
  }

  /// Appends an empty page that follows a template, as one undo step.
  ///
  /// - Parameters:
  ///   - template: The page setup of the new page.
  ///   - index: Where the page goes; at the end by default.
  /// - Returns: The new page.
  @discardableResult
  public func addPage(template: PageTemplate, at index: Int? = nil) -> Page {
    let page = Page(template: template, undoManager: undoManager)
    var new = pages
    new.insert(page, at: min(max(index ?? pages.count, 0), pages.count))
    replace(with: new, actionName: "Add Page")
    return page
  }
}
