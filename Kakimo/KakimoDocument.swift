import KakimoKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
  /// The Kakimo document package, declared as an exported type in `Info.plist`.
  static let kakimo = UTType(exportedAs: "io.github.enzoblain.kakimo.document")
}

/// The file-level document SwiftUI wraps in an `NSDocument`.
///
/// A reference document, not a value one: strokes are edited live in the model, so there is
/// no value to copy on each change. SwiftUI marks the document edited when an undoable edit
/// reaches the window's undo manager, then saves it in place on its own schedule; that is
/// what gives autosave, versions and the recovery of unsaved work after a crash.
final class KakimoDocument: ReferenceFileDocument, @unchecked Sendable {
  static let readableContentTypes: [UTType] = [.kakimo]

  /// The document model the window edits.
  let model: KakimoKit.Document

  /// The template the next new document follows, set by the "New Document from Template"
  /// command and consumed by the next ``init()``; `nil` means the default setup.
  @MainActor static var nextTemplateID: PageTemplate.ID?

  /// Creates an empty document with one page that follows the requested or default template.
  init() {
    model = MainActor.assumeIsolated {
      let id = Self.nextTemplateID
      Self.nextTemplateID = nil
      let template = pageTemplates.templates.first { $0.id == id } ?? pageTemplates.defaultTemplate
      return KakimoKit.Document(template: template)
    }
  }

  /// Opens a document package.
  ///
  /// - Throws: ``DocumentFormatError`` if the package is not a readable Kakimo document.
  required init(configuration: ReadConfiguration) throws {
    nonisolated(unsafe) let file = configuration.file
    model = try MainActor.assumeIsolated { try KakimoKit.Document(fileWrapper: file) }
  }

  /// The serialized package. `FileWrapper` is not `Sendable`, but this one is built fresh
  /// for each save and never touched again outside the write, so passing it on is safe.
  struct Snapshot: @unchecked Sendable {
    let package: FileWrapper
  }

  /// Serializes the model on the main actor, so the write itself can run off it.
  func snapshot(contentType: UTType) throws -> Snapshot {
    try MainActor.assumeIsolated { Snapshot(package: try model.fileWrapper()) }
  }

  func fileWrapper(snapshot: Snapshot, configuration: WriteConfiguration) throws -> FileWrapper {
    snapshot.package
  }
}
