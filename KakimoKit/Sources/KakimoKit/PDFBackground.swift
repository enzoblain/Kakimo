import CoreGraphics
import Foundation

/// Which page of an attached PDF a document page shows as its background.
public struct PDFPageReference: Hashable, Sendable {
  /// The name of the PDF in the document's attachments.
  public var attachment: String
  /// The page's position in the PDF, starting at 0.
  public var index: Int

  /// Creates a reference.
  ///
  /// - Parameters:
  ///   - attachment: The name of the PDF in the document's attachments.
  ///   - index: The page's position in the PDF, starting at 0.
  public init(attachment: String, index: Int) {
    self.attachment = attachment
    self.index = index
  }
}

extension DocumentContents {
  /// The name under which ``init(pdf:)`` stores the PDF in the attachments.
  public static let backgroundPDFName = "background.pdf"

  /// Builds the contents of a document with one page per page of a PDF, each showing its PDF
  /// page as the paper and sized like it, with the PDF stored as an attachment. Needs no
  /// actor, so a PDF can be read on any thread.
  ///
  /// - Parameter pdf: The bytes of the PDF file.
  /// - Throws: ``DocumentFormatError/notAPDF`` if the data is not a readable PDF.
  public init(pdf: Data) throws {
    guard let source = PDFBackground.open(pdf) else { throw DocumentFormatError.notAPDF }
    let name = Self.backgroundPDFName
    let pages = (1...source.numberOfPages).map { number in
      PageContents(
        size: source.page(at: number).map(PDFBackground.size(of:)) ?? .a4,
        pdf: PDFPageReference(attachment: name, index: number - 1))
    }
    self.init(pages: pages, attachments: [name: pdf])
  }
}

/// Reads PDF files and draws their pages, in the page's own coordinates (points, origin at the
/// top left), under the strokes.
public enum PDFBackground {
  /// Opens a PDF.
  ///
  /// - Parameter data: The bytes of the PDF file.
  /// - Returns: The document, or `nil` if the data is not a readable PDF with at least one page.
  public static func open(_ data: Data) -> CGPDFDocument? {
    guard let provider = CGDataProvider(data: data as CFData),
      let document = CGPDFDocument(provider),
      document.isUnlocked || document.unlockWithPassword(""), document.numberOfPages > 0
    else { return nil }
    return document
  }

  /// The size a PDF page is shown at: its crop box, turned as the page's own rotation says.
  ///
  /// - Parameter page: The PDF page.
  /// - Returns: The size in points.
  public static func size(of page: CGPDFPage) -> PageSize {
    let box = page.getBoxRect(.cropBox)
    let turned = page.rotationAngle % 180 != 0
    return PageSize(width: turned ? box.height : box.width, height: turned ? box.width : box.height)
  }

  /// Draws a PDF page over the whole page area.
  ///
  /// - Parameters:
  ///   - page: The PDF page.
  ///   - size: The size of the document page, in points.
  ///   - context: The context to draw into, with the page's top-left orientation.
  ///   - dirtyRect: The region being redrawn, or `nil` for the whole page.
  public static func draw(
    _ page: CGPDFPage, size: PageSize, in context: CGContext, dirtyRect: CGRect? = nil
  ) {
    let area = CGRect(x: 0, y: 0, width: size.width, height: size.height)
    context.saveGState()
    defer { context.restoreGState() }
    if let dirtyRect { context.clip(to: dirtyRect.intersection(area)) }
    // PDF space has its origin at the bottom left; the context's is at the top left.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    context.concatenate(
      page.getDrawingTransform(.cropBox, rect: area, rotate: 0, preserveAspectRatio: true))
    context.drawPDFPage(page)
  }
}
