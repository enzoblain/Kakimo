import KakimoKit
import Observation
import SwiftUI
import Synchronization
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
///
/// AppKit reads documents on its own queues, sometimes several at once (opening files,
/// Browse All Versions), and SwiftUI asks for the contents to save on a background queue too.
/// The model belongs to the main actor, so neither path touches it: a read decodes the
/// package into ``DocumentContents`` on the calling thread, and the model is built from them
/// on the main actor the first time the window asks for it; after that, the main actor keeps
/// a copy of the model's contents up to date after each edit, and a save writes that copy.
/// Nothing ever waits for the main thread, which may itself be waiting for the file access a
/// read or write holds.
final class KakimoDocument: ReferenceFileDocument {
  static let readableContentTypes: [UTType] = [.kakimo, .pdf]

  /// A PDF is opened as a new document and saved as a package, never written back as a PDF.
  static let writableContentTypes: [UTType] = [.kakimo]

  /// What the document holds, as seen from any thread.
  private enum State: Sendable {
    /// A new document, set up from a template when its model is built.
    case new
    /// A document read from a package, whose model is not built yet.
    case read(DocumentContents)
    /// The model exists. `contents` is its copy as of the last refresh on the main actor;
    /// `isCurrent` is false from an edit until the refresh that follows it.
    case built(contents: DocumentContents, isCurrent: Bool)
  }

  private let state: Mutex<State>

  /// The model, once built. Only the main actor touches it.
  @MainActor private var builtModel: KakimoKit.Document?

  /// The template the next new document follows, set by the "New Document from Template"
  /// command and consumed when that document's window first shows it; `nil` means the
  /// default setup.
  @MainActor static var nextTemplateID: PageTemplate.ID?

  /// Creates an empty document. Its page follows the requested or default template, chosen
  /// when the model is built on the main actor.
  init() {
    state = Mutex(.new)
  }

  /// Opens a document package or a PDF on whatever thread AppKit reads it, without touching the
  /// main actor. A PDF becomes a document whose pages show its pages, with the PDF attached.
  ///
  /// - Throws: ``DocumentFormatError`` if the file is not a readable Kakimo document or PDF.
  required init(configuration: ReadConfiguration) throws {
    if configuration.contentType.conforms(to: .pdf) {
      guard let data = configuration.file.regularFileContents else {
        throw DocumentFormatError.notAPDF
      }
      state = Mutex(.read(try DocumentContents(pdf: data)))
    } else {
      state = Mutex(.read(try DocumentContents(fileWrapper: configuration.file)))
    }
  }

  /// The document model the window edits, built on first use.
  @MainActor var model: KakimoKit.Document {
    if let builtModel { return builtModel }
    let model: KakimoKit.Document
    if case .read(let contents) = state.withLock({ $0 }) {
      model = KakimoKit.Document(contents: contents)
    } else {
      let id = Self.nextTemplateID
      Self.nextTemplateID = nil
      let template = pageTemplates.templates.first { $0.id == id } ?? pageTemplates.defaultTemplate
      model = KakimoKit.Document(template: template)
    }
    builtModel = model
    refreshContents()
    return model
  }

  /// Copies the model's contents for the next save, and asks to be told of the next edit.
  ///
  /// Copying is cheap: pages, layers and strokes are values that share their storage until
  /// they change, so this copies a few references per page, not the ink.
  @MainActor private func refreshContents() {
    guard let builtModel else { return }
    let contents = withObservationTracking {
      DocumentContents(builtModel)
    } onChange: { [weak self] in
      self?.contentsWillChange()
    }
    state.withLock { $0 = .built(contents: contents, isCurrent: true) }
  }

  /// Called as an edit starts, on the main thread: the copy is stale until the edit is done,
  /// so it is refreshed on the main queue right after.
  private func contentsWillChange() {
    state.withLock {
      if case .built(let contents, _) = $0 { $0 = .built(contents: contents, isCurrent: false) }
    }
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated { self?.refreshContents() }
    }
  }

  /// Takes the contents to save, on whatever thread SwiftUI asks: in practice a background
  /// queue for autosaves.
  ///
  /// - Throws: `CocoaError.userCancelled` if an edit made in the same main-thread turn has not
  ///   reached the copy yet. Rather than wait for the main thread, the save is cancelled:
  ///   AppKit shows no alert for a cancellation, keeps the document edited, and the next
  ///   autosave writes it.
  func snapshot(contentType: UTType) throws -> DocumentContents {
    if Thread.isMainThread,
      let contents = MainActor.assumeIsolated({ builtModel.map(DocumentContents.init) })
    {
      return contents
    }
    switch state.withLock({ $0 }) {
    case .new: return DocumentContents()
    case .read(let contents): return contents
    case .built(let contents, isCurrent: true): return contents
    case .built(_, isCurrent: false): throw CocoaError(.userCancelled)
    }
  }

  /// Writes the package, on whatever thread SwiftUI saves.
  func fileWrapper(snapshot: DocumentContents, configuration: WriteConfiguration) throws
    -> FileWrapper
  {
    try snapshot.fileWrapper()
  }
}
