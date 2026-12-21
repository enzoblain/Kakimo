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
      decodedImages = [:]
      formulaPages = [:]
    }
  }

  /// The attached PDFs opened so far, by attachment name: opening one parses its structure,
  /// which a page must not repeat each time it is drawn.
  @ObservationIgnored private var pdfDocuments: [String: CGPDFDocument] = [:]

  /// The attached PDFs opened for text selection, by attachment name.
  @ObservationIgnored private var textDocuments: [String: PDFDocument] = [:]

  /// The attached pictures decoded so far, by attachment name: a page draws them on every
  /// repaint, and decoding a photo takes far longer than a frame.
  @ObservationIgnored private var decodedImages: [String: CGImage] = [:]

  /// The cached formula PDFs opened so far, by attachment name, for the same reason.
  @ObservationIgnored private var formulaPages: [String: CGPDFPage] = [:]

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
    insertPage(at: pages.count, size: size)
  }

  /// Inserts an empty page, as one undo step.
  ///
  /// - Parameters:
  ///   - index: Where the page goes, 0 being before the first page and `pages.count` the end.
  ///     Out-of-range values are clamped.
  ///   - size: The new page's size; by default the size of the page before it (the first
  ///     page's for position 0), so a document keeps its paper format.
  /// - Returns: The new page.
  @discardableResult
  public func insertPage(at index: Int, size: PageSize? = nil) -> Page {
    let index = min(max(index, 0), pages.count)
    let neighbour = pages[max(index - 1, 0)]
    let page = Page(size: size ?? neighbour.size, undoManager: undoManager)
    var new = pages
    new.insert(page, at: index)
    replace(with: new, actionName: "Add Page")
    return page
  }

  /// Appends the pages of a PDF at the end, each showing its PDF page as the paper and sized
  /// like it, as one undo step. The PDF is stored as a new attachment.
  ///
  /// - Parameter pdf: The bytes of the PDF file.
  /// - Returns: The number of pages added.
  /// - Throws: ``DocumentFormatError/notAPDF`` if the data is not a readable PDF.
  @discardableResult
  public func appendPDF(_ pdf: Data) throws -> Int {
    guard let source = PDFBackground.open(pdf) else { throw DocumentFormatError.notAPDF }
    var number = 1
    var name = "appended-\(number).pdf"
    while attachments[name] != nil {
      number += 1
      name = "appended-\(number).pdf"
    }
    attachments[name] = pdf
    let added = (1...source.numberOfPages).map { number in
      Page(
        size: source.page(at: number).map(PDFBackground.size(of:)) ?? .a4, layers: [],
        pdf: PDFPageReference(attachment: name, index: number - 1), undoManager: undoManager)
    }
    replace(with: pages + added, actionName: "Append PDF Pages")
    return added.count
  }

  /// Gives every page the same paper, as one undo step.
  ///
  /// - Parameter background: The paper: its color and pattern.
  public func setBackgroundOnAllPages(_ background: PageBackground) {
    guard let undoManager else {
      for page in pages { page.setBackground(background) }
      return
    }
    undoManager.beginUndoGrouping()
    for page in pages { page.setBackground(background) }
    undoManager.endUndoGrouping()
    undoManager.setActionName(localized("Change Paper"))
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
      images: source.images, formulas: source.formulas, undoManager: undoManager)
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
      undoManager.setActionName(localized(actionName))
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

  /// The decoded picture of an attachment, at its full resolution.
  ///
  /// - Parameter name: The attachment's file name.
  /// - Returns: The image, or `nil` if the attachment is missing or not a picture. It is decoded
  ///   once and kept until the attachments change.
  public func image(named name: String) -> CGImage? {
    if let cached = decodedImages[name] { return cached }
    guard let data = attachments[name], let image = ImageRenderer.decode(data) else { return nil }
    decodedImages[name] = image
    return image
  }

  /// Stores a picture in the package and places it on a page, as one undo step.
  ///
  /// The bytes are kept as they are, so the picture exports at its original resolution. The
  /// picture is shown at its pixel size at 72 dpi, shrunk to fit inside the page with a margin,
  /// and centered on `center`, kept inside the page.
  ///
  /// - Parameters:
  ///   - data: The bytes of the picture, in any format ImageIO reads.
  ///   - page: A page of this document.
  ///   - center: Where the picture's center goes, in page coordinates; the page's center by
  ///     default.
  ///   - area: A rectangle the user dragged: the picture then keeps its shape and fills as
  ///     much of it as it can, centered, as in Xournal++, instead of its natural size.
  /// - Returns: The placed picture, or `nil` if the data is not a picture.
  @discardableResult
  public func insertImage(
    data: Data, on page: Page, centeredAt center: CGPoint? = nil, fitting area: CGRect? = nil
  ) -> PageImage? {
    guard let picture = ImageRenderer.decode(data), picture.width > 0, picture.height > 0
    else { return nil }
    var size = CGSize(width: picture.width, height: picture.height)
    let room = CGSize(width: page.size.width * 0.8, height: page.size.height * 0.8)
    var fit = min(1, room.width / size.width, room.height / size.height)
    var target = center ?? CGPoint(x: page.size.width / 2, y: page.size.height / 2)
    if let area = area?.standardized, area.width >= 1, area.height >= 1 {
      fit = min(area.width / size.width, area.height / size.height)
      target = CGPoint(x: area.midX, y: area.midY)
    }
    size = CGSize(width: size.width * fit, height: size.height * fit)
    let origin = CGPoint(
      x: min(max(target.x - size.width / 2, 0), max(page.size.width - size.width, 0)),
      y: min(max(target.y - size.height / 2, 0), max(page.size.height - size.height, 0)))
    let name = "image-\(UUID().uuidString.lowercased()).\(ImageRenderer.fileExtension(of: data))"
    attachments[name] = data
    decodedImages[name] = picture
    let placed = PageImage(attachment: name, rect: CGRect(origin: origin, size: size))
    page.add(placed)
    return placed
  }

  /// The selection of a page as a clipboard that carries the files of its pictures and
  /// formulas, so it can be pasted into another document.
  ///
  /// - Parameter page: A page of this document.
  /// - Returns: The clipboard, or `nil` if nothing is selected.
  public func clipboard(of page: Page) -> StrokeClipboard? {
    page.copySelection()?.including(attachmentsFrom: attachments)
  }

  /// Pastes a clipboard onto a page, as one undo step, and selects what was pasted. It lands
  /// where it was copied from, unless the same content is still there, in which case it moves
  /// down and to the right so it does not hide it (see ``Page/pasteOffset(for:step:)``).
  /// Files of pictures and formulas this document does not have yet are added first.
  ///
  /// - Parameters:
  ///   - clipboard: The content to paste.
  ///   - page: A page of this document.
  public func paste(_ clipboard: StrokeClipboard, on page: Page) {
    guard !clipboard.isEmpty else { return }
    let missing = clipboard.attachments.filter { attachments[$0.key] == nil }
    if !missing.isEmpty { attachments.merge(missing) { current, _ in current } }
    let offset = page.pasteOffset(for: clipboard)
    page.paste(clipboard, dx: offset.dx, dy: offset.dy)
  }

  /// The cached PDF page of a formula.
  ///
  /// - Parameter name: The attachment's file name.
  /// - Returns: The page, or `nil` if the attachment is missing or not a PDF.
  public func formulaPage(named name: String) -> CGPDFPage? {
    if let cached = formulaPages[name] { return cached }
    guard let data = attachments[name], let page = FormulaRenderer.page(of: data) else {
      return nil
    }
    formulaPages[name] = page
    return page
  }

  /// Stores a rendered formula in the package and places it on a page, as one undo step.
  ///
  /// - Parameters:
  ///   - rendering: The formula as TeX or the math-only renderer drew it.
  ///   - source: The math it was rendered from.
  ///   - packages: The extra packages it was rendered with.
  ///   - color: Red, green, blue and alpha it was rendered with.
  ///   - fontSize: The size it was rendered at, in points.
  ///   - page: A page of this document.
  ///   - origin: Where the formula's top-left corner goes, in page coordinates: the point
  ///     clicked, as in Xournal++. Without one, the formula is centered on the page. Either
  ///     way it is pushed back inside the page when it would cross an edge and fits.
  /// - Returns: The placed formula.
  @discardableResult
  public func insertFormula(
    _ rendering: LaTeXRendering, source: String, packages: [String], color: [Double],
    fontSize: Double, on page: Page, at origin: CGPoint? = nil
  ) -> PageFormula {
    let size = rendering.size
    let corner =
      origin
      ?? CGPoint(x: (page.size.width - size.width) / 2, y: (page.size.height - size.height) / 2)
    let clamped = CGPoint(
      x: min(max(corner.x, 0), max(page.size.width - size.width, 0)),
      y: min(max(corner.y, 0), max(page.size.height - size.height, 0)))
    let placed = PageFormula(
      source: source, packages: packages, rect: CGRect(origin: clamped, size: size),
      color: color, fontSize: fontSize, attachment: store(rendering))
    page.add(placed)
    return placed
  }

  /// Gives a formula a new source or style, as one undo step: the formula keeps its top-left
  /// corner and takes the size of the new rendering.
  ///
  /// - Parameters:
  ///   - id: The formula's identity.
  ///   - rendering: The new rendering.
  ///   - source: The math it was rendered from.
  ///   - packages: The extra packages it was rendered with.
  ///   - color: Red, green, blue and alpha it was rendered with.
  ///   - fontSize: The size it was rendered at, in points.
  ///   - page: The page holding the formula.
  /// - Returns: Whether the page had that formula.
  @discardableResult
  public func updateFormula(
    _ id: PageFormula.ID, with rendering: LaTeXRendering, source: String, packages: [String],
    color: [Double], fontSize: Double, on page: Page
  ) -> Bool {
    guard var formula = page.formulas.first(where: { $0.id == id }) else { return false }
    formula.source = source
    formula.packages = packages
    formula.color = color
    formula.fontSize = max(fontSize, 1)
    formula.rect.size = rendering.size
    // Unchanged output keeps its attachment, so an edit that changes nothing adds no file.
    if attachments[formula.attachment] != rendering.pdfData {
      formula.attachment = store(rendering)
    }
    return page.update(formula)
  }

  /// Keeps a rendering's PDF under a new attachment name.
  private func store(_ rendering: LaTeXRendering) -> String {
    let name = "formula-\(UUID().uuidString.lowercased()).pdf"
    attachments[name] = rendering.pdfData
    return name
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
  ///   - rectangle: Whether to take the text inside the rectangle the points span.
  /// - Returns: The selected text, or `nil` if the page has no PDF or the drag covers no text.
  public func selectText(
    on page: Page, from start: CGPoint, to end: CGPoint, rectangle: Bool = false
  ) -> PDFTextSelection? {
    guard let drawing = pdfPage(of: page), let text = textPage(of: page) else { return nil }
    return PDFText.select(
      on: text, drawing: drawing, size: page.size, from: start, to: end, rectangle: rectangle)
  }

  /// Selects the word or the line of a page's PDF under a point.
  ///
  /// - Parameters:
  ///   - page: A page of this document.
  ///   - point: Where the click is, in page coordinates.
  ///   - unit: Whether to take the word or the line.
  /// - Returns: The selected text, or `nil` if the page has no PDF or no text is under the point.
  public func selectText(on page: Page, at point: CGPoint, unit: PDFText.Unit)
    -> PDFTextSelection?
  {
    guard let drawing = pdfPage(of: page), let text = textPage(of: page) else { return nil }
    return PDFText.select(on: text, drawing: drawing, size: page.size, at: point, unit: unit)
  }

  /// The PDF page of a page in PDFKit's model, which knows the text. The PDF is opened once
  /// and kept until the attachments change.
  private func textPage(of page: Page) -> PDFPage? {
    guard let reference = page.pdf else { return nil }
    let source: PDFDocument
    if let cached = textDocuments[reference.attachment] {
      source = cached
    } else if let data = attachments[reference.attachment], let opened = PDFDocument(data: data) {
      textDocuments[reference.attachment] = opened
      source = opened
    } else {
      return nil
    }
    return source.page(at: reference.index)
  }
}
