import Foundation

/// Everything a document holds, as plain values: what a package is read into and written from.
///
/// ``Document`` and ``Page`` belong to the main actor, but AppKit reads and writes documents on
/// its own queues. This value crosses between them: a package is read into contents on any
/// thread, then built into a ``Document`` on the main actor; a save takes the contents of a
/// ``Document`` on the main actor, then writes them on any thread. Neither side ever has to
/// wait for the other.
public struct DocumentContents: Hashable, Sendable {
  /// One page, as values.
  public struct PageContents: Hashable, Sendable {
    /// The page size.
    public var size: PageSize
    /// The paper.
    public var background: PageBackground
    /// The layers from bottom to top. Never empty.
    public var layers: [Layer]
    /// The active layer, always one of ``layers``.
    public var activeLayerID: Layer.ID
    /// The PDF page shown as the paper, if any.
    public var pdf: PDFPageReference?
    /// The highlights over the page's text.
    public var highlights: [Highlight]
    /// The text boxes on the page.
    public var textBoxes: [TextBox]
    /// The pictures on the page.
    public var images: [PageImage]
    /// The LaTeX formulas on the page.
    public var formulas: [PageFormula]

    /// Creates a page's contents, with the same rules as ``Page``.
    ///
    /// - Parameters:
    ///   - size: The page size.
    ///   - background: The paper.
    ///   - layers: The layers from bottom to top; a page given none gets one empty layer.
    ///   - activeLayerID: The active layer; the top layer if it is `nil` or not among `layers`.
    ///   - pdf: The PDF page shown as the paper, if any.
    ///   - highlights: The highlights over the page's text.
    ///   - textBoxes: The text boxes on the page.
    ///   - images: The pictures on the page.
    ///   - formulas: The LaTeX formulas on the page.
    public init(
      size: PageSize = .a4, background: PageBackground = .plain, layers: [Layer] = [],
      activeLayerID: Layer.ID? = nil, pdf: PDFPageReference? = nil,
      highlights: [Highlight] = [], textBoxes: [TextBox] = [], images: [PageImage] = [],
      formulas: [PageFormula] = []
    ) {
      self.pdf = pdf
      self.highlights = highlights
      self.textBoxes = textBoxes
      self.images = images
      self.formulas = formulas
      let layers = layers.isEmpty ? [Layer()] : layers
      self.size = size
      self.background = background
      self.layers = layers
      self.activeLayerID =
        layers.first { $0.id == activeLayerID }?.id ?? layers[layers.count - 1].id
    }
  }

  /// The pages, in reading order. Never empty.
  public var pages: [PageContents]

  /// The files stored in the package, keyed by file name.
  public var attachments: [String: Data]

  /// Creates contents.
  ///
  /// - Parameters:
  ///   - pages: The pages; contents given none hold one empty A4 page, as ``Document`` does.
  ///   - attachments: The files stored in the package, keyed by file name.
  public init(pages: [PageContents] = [], attachments: [String: Data] = [:]) {
    self.pages = pages.isEmpty ? [PageContents()] : pages
    self.attachments = attachments
  }

  /// Takes the current contents of a document.
  ///
  /// - Parameter document: The document; it is not changed.
  @MainActor public init(_ document: Document) {
    self.init(
      pages: document.pages.map { page in
        PageContents(
          size: page.size, background: page.background, layers: page.layers,
          activeLayerID: page.activeLayerID, pdf: page.pdf, highlights: page.highlights,
          textBoxes: page.textBoxes, images: page.images,
          formulas: page.formulas)
      },
      attachments: document.attachments)
  }
}

extension Document {
  /// Builds a document from contents read earlier, possibly on another thread.
  ///
  /// - Parameters:
  ///   - contents: What the document holds.
  ///   - undoManager: Where edits are recorded for undo.
  public convenience init(contents: DocumentContents, undoManager: UndoManager? = nil) {
    self.init(
      pages: contents.pages.map { page in
        Page(
          size: page.size, background: page.background, layers: page.layers,
          activeLayerID: page.activeLayerID, pdf: page.pdf, highlights: page.highlights,
          textBoxes: page.textBoxes, images: page.images,
          formulas: page.formulas)
      },
      attachments: contents.attachments, undoManager: undoManager)
  }

  /// Opens a document from a package. To read a package off the main actor, read it into
  /// ``DocumentContents/init(fileWrapper:)`` and build the document later with
  /// ``init(contents:undoManager:)``.
  ///
  /// - Parameters:
  ///   - fileWrapper: The package, as `NSDocument.read(from:ofType:)` or
  ///     `FileWrapper(url:options:)` give it.
  ///   - undoManager: Where edits are recorded for undo.
  /// - Throws: The errors of ``DocumentContents/init(fileWrapper:)``.
  public convenience init(fileWrapper: FileWrapper, undoManager: UndoManager? = nil) throws {
    self.init(contents: try DocumentContents(fileWrapper: fileWrapper), undoManager: undoManager)
  }

  /// Writes the document as a package. To write off the main actor, take its
  /// ``DocumentContents`` here and call ``DocumentContents/fileWrapper()`` there.
  ///
  /// - Returns: The package; see ``DocumentContents/fileWrapper()``.
  /// - Throws: The errors of ``DocumentContents/fileWrapper()``.
  public func fileWrapper() throws -> FileWrapper {
    try DocumentContents(self).fileWrapper()
  }
}
