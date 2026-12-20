import CoreGraphics
import Foundation

/// Writes a document as a PDF with its annotations flattened: every page is drawn as one PDF
/// page holding the paper, the highlights, the pictures at their original resolution, the
/// visible strokes and the text boxes.
public enum PDFExporter {
  /// Exports a document.
  ///
  /// A page that shows a PDF page draws it as vector content, not as a picture, so its text
  /// stays selectable and searchable in the result. Hidden layers are left out.
  ///
  /// - Parameter document: The document to export.
  /// - Returns: The bytes of the PDF file, or `nil` if the PDF context cannot be created.
  @MainActor
  public static func export(_ document: Document) -> Data? {
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data) else { return nil }
    var firstBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let context = CGContext(consumer: consumer, mediaBox: &firstBox, nil) else {
      return nil
    }
    for page in document.pages {
      var box = CGRect(x: 0, y: 0, width: page.size.width, height: page.size.height)
      let info = [kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)]
      context.beginPDFPage(info as CFDictionary)
      // PDF space has its origin at the bottom left; pages are drawn from the top left.
      context.translateBy(x: 0, y: box.height)
      context.scaleBy(x: 1, y: -1)
      draw(page, of: document, in: context)
      context.endPDFPage()
    }
    context.closePDF()
    return data as Data
  }

  /// Draws one page the way it appears on screen, without the editing overlays.
  @MainActor
  private static func draw(_ page: Page, of document: Document, in context: CGContext) {
    let pdfPage = document.pdfPage(of: page)
    if let pdfPage {
      BackgroundRenderer.draw(.plain, size: page.size, in: context)
      PDFBackground.draw(pdfPage, size: page.size, in: context)
    } else {
      BackgroundRenderer.draw(page.background, size: page.size, in: context)
    }
    HighlightRenderer.draw(page.highlights, in: context)
    ImageRenderer.draw(page.images, source: document.image(named:), in: context)
    FormulaRenderer.draw(page.formulas, source: document.formulaPage(named:), in: context)
    StrokeRenderer.draw(
      page.visibleStrokes, in: context,
      whiteout: page.background.whiteoutColor(showsPDF: pdfPage != nil))
    TextRenderer.draw(page.textBoxes, in: context)
    ObjectLink.addAnnotations(
      images: page.images, textBoxes: page.textBoxes, pageHeight: page.size.height,
      in: context)
  }
}
