import AppKit
import KakimoKit
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import Kakimo

/// Opens, saves and autosaves documents through the `NSDocument` SwiftUI builds for
/// ``KakimoDocument``, inside the running app, the way AppKit does when a user works.
///
/// Serialized: one test blocks the main thread on purpose, which would stall the others.
/// The time limit names a test that deadlocks instead of leaving CI hanging.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct DocumentIntegrationTests {
  private let typeName = UTType.kakimo.identifier

  /// How long a step may take before the test counts it as stuck.
  private let timeout = DispatchTimeInterval.seconds(10)

  private func makeContents() -> DocumentContents {
    let stroke = Stroke(
      points: (0..<40).map { index in
        StrokePoint(
          x: 50 + Double(index) * 4, y: 80 + Double(index % 7), pressure: 0.6, tiltX: 0.2,
          tiltY: 0.1, time: Double(index) * 0.008)
      })
    return DocumentContents(
      pages: [
        .init(
          background: PageBackground(style: .ruledWithMargin, paperColor: [1, 0.98, 0.9, 1]),
          layers: [Layer(name: "Ink", strokes: [stroke])]),
        .init(background: PageBackground(style: .grid)),
      ],
      attachments: ["notes.txt": Data("attached".utf8)])
  }

  /// Writes contents to a new package in the app's temporary folder.
  private func writePackage(_ contents: DocumentContents) throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString).appendingPathExtension(DocumentFormat.fileExtension)
    try contents.fileWrapper().write(to: url, options: .atomic, originalContentsURL: nil)
    return url
  }

  /// Opens a document the way File > Open does, without showing a window.
  private func open(_ url: URL) throws -> NSDocument {
    try NSDocumentController.shared.makeDocument(withContentsOf: url, ofType: typeName)
  }

  /// What a save of the document would write.
  private func savedContents(of document: NSDocument) throws -> DocumentContents {
    try DocumentContents(fileWrapper: document.fileWrapper(ofType: typeName))
  }

  /// The ``KakimoDocument`` inside SwiftUI's `NSDocument`. SwiftUI keeps it in a private
  /// property, so the test looks for it by type rather than by name.
  private func kakimoDocument(in document: NSDocument) throws -> KakimoDocument {
    func find(_ value: Any, depth: Int) -> KakimoDocument? {
      if let found = value as? KakimoDocument { return found }
      guard depth < 6 else { return nil }
      var mirror: Mirror? = Mirror(reflecting: value)
      while let current = mirror {
        for child in current.children {
          if let found = find(child.value, depth: depth + 1) { return found }
        }
        mirror = current.superclassMirror
      }
      return nil
    }
    return try #require(find(document, depth: 0), "SwiftUI's document holds no KakimoDocument")
  }

  /// Lets the main queue run what an edit scheduled, as it does before AppKit's autosave timer
  /// fires: the document refreshes its copy to save there.
  private func finishEdit() async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async { continuation.resume() }
    }
  }

  /// Runs `body` on a background thread while the main thread blocks, as it does while it
  /// waits for file access. Fails if `body` does not finish in time, which is what a read or
  /// write that waits for the main thread does.
  private func runInBackgroundWhileMainWaits(_ body: @escaping @Sendable () throws -> Void)
    -> Result<Void, any Error>?
  {
    let done = DispatchSemaphore(value: 0)
    let result = Mutex<Result<Void, any Error>?>(nil)
    Thread.detachNewThread {
      let outcome = Result { try body() }
      result.withLock { $0 = outcome }
      done.signal()
    }
    guard done.wait(timeout: .now() + timeout) == .success else { return nil }
    return result.withLock { $0 }
  }

  // MARK: Tests

  @Test func documentClassAutosavesInPlaceAndKeepsVersions() {
    let documentClass = NSDocumentController.shared.documentClass(forType: typeName)
    let type = documentClass as? NSDocument.Type
    #expect(type?.autosavesInPlace == true)
    #expect(type?.preservesVersions == true)
    // AppKit may read several documents at once off the main thread: every read path must
    // stay off the main actor, which the tests below check.
    #expect(type?.canConcurrentlyReadDocuments(ofType: typeName) == true)
  }

  @Test func opensAPDFAsADocumentAndSavesItAsAPackage() throws {
    let data = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let consumer = try #require(CGDataConsumer(data: data))
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    for _ in 0..<3 {
      context.beginPDFPage(nil)
      context.endPDFPage()
    }
    context.closePDF()
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString).appendingPathExtension("pdf")
    try (data as Data).write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    let document = try NSDocumentController.shared.makeDocument(
      withContentsOf: url, ofType: UTType.pdf.identifier)
    let saved = try savedContents(of: document)
    #expect(saved.pages.count == 3)
    #expect(saved.pages.map(\.pdf?.index) == [0, 1, 2])
    #expect(saved.attachments[DocumentContents.backgroundPDFName] == data as Data)
  }

  @Test func savesWhatItOpenedThroughTheDocumentPath() throws {
    let original = makeContents()
    let url = try writePackage(original)
    defer { try? FileManager.default.removeItem(at: url) }

    let document = try open(url)
    #expect(try savedContents(of: document) == original)

    // Once the window builds the model, saves come from the model.
    let model = try kakimoDocument(in: document).model
    #expect(model.pages.count == original.pages.count)
    #expect(try savedContents(of: document) == original)
  }

  @Test func readsAndSavesOffTheMainThreadWhileItWaits() throws {
    let original = makeContents()
    let url = try writePackage(original)
    defer { try? FileManager.default.removeItem(at: url) }

    // Several documents read at once on background threads, as AppKit does when it can read
    // concurrently, then saved there before any window shows them (Browse All Versions).
    let caller = BackgroundCaller(controller: .shared, typeName: typeName)
    let outcome = runInBackgroundWhileMainWaits {
      let errors = Mutex<[any Error]>([])
      DispatchQueue.concurrentPerform(iterations: 4) { _ in
        do {
          let document = try caller.open(url)
          let saved = try DocumentContents(fileWrapper: caller.fileWrapper(of: document))
          guard saved == original else { throw CocoaError(.fileReadCorruptFile) }
        } catch {
          errors.withLock { $0.append(error) }
        }
      }
      if let error = errors.withLock({ $0.first }) { throw error }
    }
    let result = try #require(outcome, "Reading off the main thread waited for the main thread")
    try result.get()
  }

  @Test func autosaveInPlaceWritesTheEditForTheNextLaunch() async throws {
    let url = try writePackage(makeContents())
    defer { try? FileManager.default.removeItem(at: url) }

    let document = try open(url)
    let model = try kakimoDocument(in: document).model
    model.pages[0].add(Stroke(points: [StrokePoint(x: 10, y: 10), StrokePoint(x: 90, y: 40)]))
    model.addPage()
    document.updateChangeCount(.changeDone)
    await finishEdit()
    try await document.autosave(withImplicitCancellability: false)
    #expect(!document.hasUnautosavedChanges)

    // A relaunch after the app is killed opens the file again: a fresh document from the
    // same URL must hold the edit.
    let reopened = try open(url)
    let saved = try savedContents(of: reopened)
    #expect(saved == DocumentContents(model))
    #expect(saved.pages.count == 3)
    #expect(saved.pages[0].layers[0].strokes.count == 2)
  }

  @Test func typingInATextBoxMarksTheDocumentEditedAndIsSaved() throws {
    let document = try NSDocumentController.shared.makeUntitledDocument(ofType: typeName)
    let model = try kakimoDocument(in: document).model
    model.undoManager = document.undoManager
    let page = model.pages[0]

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 800), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let view = StrokeInputView(frame: window.contentLayoutRect)
    view.pageSize = CGSize(width: page.size.width, height: page.size.height)
    view.tool = .text
    view.onTextPreview = { page.previewTextBox($0) }
    view.onTextCommit = { page.commitText($0, replacing: $1) }
    window.contentView = view

    let click = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: NSPoint(x: 100, y: 600), modifierFlags: [],
        timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
        clickCount: 1, pressure: 1))
    view.mouseDown(with: click)
    let editor = try #require(window.firstResponder as? NSTextView)
    editor.insertText("Hello", replacementRange: NSRange(location: NSNotFound, length: 0))
    let undoManager = try #require(document.undoManager)
    #expect(undoManager === page.undoManager)
    // AppKit closes the keystroke's undo group at the end of the event; a test runs outside
    // the event loop, so it closes the group itself.
    #expect(undoManager.groupingLevel == 1)
    undoManager.endUndoGrouping()
    #expect(
      undoManager.undoActionName
        == Bundle.main.localizedString(forKey: "Edit Text", value: nil, table: nil))
    RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.2))

    // The edit is still open: nothing ended it, yet the document knows it changed.
    #expect(document.isDocumentEdited)
    let saved = try savedContents(of: document)
    #expect(saved.pages[0].textBoxes.map(\.text) == ["Hello"])

    // Closing the window ends the edit, keeping the text and its single undo step.
    window.close()
    #expect(editor.superview == nil)
    #expect(page.textBoxes.map(\.text) == ["Hello"])
    undoManager.undo()
    #expect(page.textBoxes.isEmpty)
  }

  @Test func autosaveKeepsAnUntitledDocumentForRecovery() async throws {
    let document = try NSDocumentController.shared.makeUntitledDocument(ofType: typeName)
    let model = try kakimoDocument(in: document).model
    model.pages[0].add(Stroke(points: [StrokePoint(x: 20, y: 20), StrokePoint(x: 60, y: 80)]))
    document.updateChangeCount(.changeDone)
    await finishEdit()
    try await document.autosave(withImplicitCancellability: false)

    // Crash recovery reopens an untitled document from its autosaved copy.
    let autosaved = try #require(document.autosavedContentsFileURL)
    defer { try? FileManager.default.removeItem(at: autosaved) }
    let recovered = try NSDocumentController.shared.makeDocument(
      for: nil, withContentsOf: autosaved, ofType: typeName)
    #expect(try savedContents(of: recovered) == DocumentContents(model))
  }
}

/// Calls the document methods AppKit calls off the main thread, the way AppKit calls them:
/// through the Objective-C runtime. Swift marks them as main-actor methods, so a direct call
/// from a background thread does not compile.
private struct BackgroundCaller: @unchecked Sendable {
  // Only read: AppKit's own reading queues share the controller the same way.
  let controller: NSDocumentController
  let typeName: String

  private typealias OpenFunction =
    @convention(c) (
      AnyObject, Selector, NSURL, NSString, AutoreleasingUnsafeMutablePointer<NSError?>
    ) -> NSDocument?
  private typealias FileWrapperFunction =
    @convention(c) (
      AnyObject, Selector, NSString, AutoreleasingUnsafeMutablePointer<NSError?>
    ) -> FileWrapper?

  private func function<F>(_ selector: Selector, of object: AnyObject, as _: F.Type) -> F {
    unsafeBitCast(class_getMethodImplementation(type(of: object), selector), to: F.self)
  }

  /// `makeDocument(withContentsOf:ofType:)`, on the calling thread.
  func open(_ url: URL) throws -> NSDocument {
    let selector = NSSelectorFromString("makeDocumentWithContentsOfURL:ofType:error:")
    var error: NSError?
    let call = function(selector, of: controller, as: OpenFunction.self)
    guard let document = call(controller, selector, url as NSURL, typeName as NSString, &error)
    else { throw error ?? CocoaError(.fileReadUnknown) }
    return document
  }

  /// `fileWrapper(ofType:)`, on the calling thread.
  func fileWrapper(of document: NSDocument) throws -> FileWrapper {
    let selector = NSSelectorFromString("fileWrapperOfType:error:")
    var error: NSError?
    let call = function(selector, of: document, as: FileWrapperFunction.self)
    guard let wrapper = call(document, selector, typeName as NSString, &error) else {
      throw error ?? CocoaError(.fileWriteUnknown)
    }
    return wrapper
  }
}
