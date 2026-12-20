import CoreGraphics
import Foundation
import Observation
import PDFKit

/// An ordered list of pages, with page operations that are all undoable.
///
/// A document always has at least one page. Structural edits (add, delete, duplicate, move)
/// record the page list before and after on the `UndoManager`, so undo restores the very same
/// ``Page`` objects, with their own stroke history, in their old order.
@MainActor @Observable
public final class Document {
  /// The pages, in reading order. Never empty.
  public private(set) var pages: [Page]

  /// Files stored in the document package, such as a background PDF or an inserted image,
  /// keyed by file name. Elements refer to them by that name. Not undoable: editing the
  /// elements that use an attachment is.
  ///
  /// A name is a single path component that does not start with a period; saving a document
  /// with any other name throws ``DocumentFormatError/invalidAttachmentName(_:)``.
  public var attachments: [String: Data] {
    didSet {
      pdfDocuments = [:]
      textDocuments = [:]
    }
  }

  /// The attached PDFs opened so far, by attachment name: opening one parses its structure,
  /// which a page must not repeat each time it is drawn.
  @ObservationIgnored private var pdfDocuments: [String: CGPDFDocument] = [:]

  /// The attached PDFs opened for text selection, by attachment name.
  @ObservationIgnored private var textDocuments: [String: PDFDocument] = [:]

  /// Where edits are recorded. Setting it also hands it to every page, so strokes and page
  /// operations share one undo history.
  @ObservationIgnored public var undoManager: UndoManager? {
    didSet { for page in pages { page.undoManager = undoManager } }
  }

  /// Creates a document.
  ///
  /// - Parameters:
  ///   - pages: The initial pages; a document given none starts with one empty A4 page.
  ///   - attachments: The files stored in the package, keyed by file name.
  ///   - undoManager: Where edits are recorded for undo.
  public init(
    pages: [Page] = [], attachments: [String: Data] = [:], undoManager: UndoManager? = nil
  ) {
    self.pages = pages.isEmpty ? [Page()] : pages
    self.attachments = attachments
    self.undoManager = undoManager
    for page in self.pages { page.undoManager = undoManager }
  }

  /// Appends an empty page at the end, as one undo step.
  ///
  /// - Parameter size: The new page's size; by default the size of the last page, so a
  ///   document keeps its paper format.
  /// - Returns: The new page.
  @discardableResult
  public func addPage(size: PageSize? = nil) -> Page {
    let page = Page(size: size ?? pages[pages.count - 1].size, undoManager: undoManager)
    replace(with: pages + [page], actionName: "Add Page")
    return page
  }

  /// Deletes a page, as one undo step. The only page of a document cannot be deleted.
  ///
  /// - Parameter index: The page's position.
  /// - Returns: Whether a page was deleted.
  @discardableResult
  public func deletePage(at index: Int) -> Bool {
    guard pages.indices.contains(index), pages.count > 1 else { return false }
    var new = pages
    new.remove(at: index)
    replace(with: new, actionName: "Delete Page")
    return true
  }

  /// Inserts a copy of a page right after it, as one undo step. The copy has its own undo
  /// history but the same size and layers.
  ///
  /// - Parameter index: The position of the page to copy.
  /// - Returns: The copy, or `nil` if `index` is out of range.
  @discardableResult
  public func duplicatePage(at index: Int) -> Page? {
    guard pages.indices.contains(index) else { return nil }
    let source = pages[index]
    let copy = Page(
      size: source.size, background: source.background, layers: source.layers,
      activeLayerID: source.activeLayerID, pdf: source.pdf, highlights: source.highlights,
      textBoxes: source.textBoxes,
      undoManager: undoManager)
    var new = pages
    new.insert(copy, at: index + 1)
    replace(with: new, actionName: "Duplicate Page")
    return copy
  }

  /// Moves a page to another position, as one undo step.
  ///
  /// - Parameters:
  ///   - source: The page's current position.
  ///   - destination: The position it ends at, once moved.
  /// - Returns: Whether the order changed.
  @discardableResult
  public func movePage(from source: Int, to destination: Int) -> Bool {
    guard pages.indices.contains(source), pages.indices.contains(destination),
      source != destination
    else { return false }
    var new = pages
    new.insert(new.remove(at: source), at: destination)
    replace(with: new, actionName: "Move Page")
    return true
  }

  /// Replaces the page list and records the change.
  func replace(with new: [Page], actionName: String) {
    let old = pages
    pages = new
    record(from: old, to: new, actionName: actionName)
  }

  /// Registers the undo that restores `old`; running it registers the redo that restores `new`.
  private func record(from old: [Page], to new: [Page], actionName: String) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: self) { document in
      MainActor.assumeIsolated {
        document.pages = old
        document.record(from: new, to: old, actionName: actionName)
      }
    }
    if !undoManager.isUndoing && !undoManager.isRedoing {
      undoManager.setActionName(actionName)
    }
  }
}

extension Document {
  /// Creates a document from a PDF; see ``DocumentContents/init(pdf:)``.
  ///
  /// - Parameters:
  ///   - pdf: The bytes of the PDF file.
  ///   - undoManager: Where edits are recorded for undo.
  /// - Throws: ``DocumentFormatError/notAPDF`` if the data is not a readable PDF.
  public convenience init(pdf: Data, undoManager: UndoManager? = nil) throws {
    self.init(contents: try DocumentContents(pdf: pdf), undoManager: undoManager)
  }

  /// The PDF page a page shows as its paper.
  ///
  /// - Parameter page: A page of this document.
  /// - Returns: The PDF page, or `nil` if the page has none or its attachment is missing or
  ///   unreadable. The PDF is opened once and kept until the attachments change.
  public func pdfPage(of page: Page) -> CGPDFPage? {
    guard let reference = page.pdf else { return nil }
    let source: CGPDFDocument
    if let cached = pdfDocuments[reference.attachment] {
      source = cached
    } else if let data = attachments[reference.attachment], let opened = PDFBackground.open(data) {
      pdfDocuments[reference.attachment] = opened
      source = opened
    } else {
      return nil
    }
    return source.page(at: reference.index + 1)
  }

  /// Selects the text of a page's PDF between two points.
  ///
  /// - Parameters:
  ///   - page: A page of this document.
  ///   - start: Where the drag began, in page coordinates.
  ///   - end: Where the drag is, in page coordinates.
  /// - Returns: The selection, or `nil` if the page has no PDF or the drag covers no text.
  public func selectText(on page: Page, from start: CGPoint, to end: CGPoint) -> PDFTextSelection? {
    guard let reference = page.pdf, let drawing = pdfPage(of: page) else { return nil }
    let source: PDFDocument
    if let cached = textDocuments[reference.attachment] {
      source = cached
    } else if let data = attachments[reference.attachment], let opened = PDFDocument(data: data) {
      textDocuments[reference.attachment] = opened
      source = opened
    } else {
      return nil
    }
    guard let text = source.page(at: reference.index) else { return nil }
    return PDFText.select(on: text, drawing: drawing, size: page.size, from: start, to: end)
  }
}
