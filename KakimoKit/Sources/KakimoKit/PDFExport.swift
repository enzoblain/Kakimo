import CoreGraphics
import Foundation

/// Writes a document as a PDF with its annotations flattened: every page is drawn as one PDF
/// page holding the paper, the highlights and the visible strokes.
public enum PDFExporter {
  /// Exports a document.
  ///
  /// A page that shows a PDF page draws it as vector content, not as a picture, so its text
  /// stays selectable and searchable in the result. Hidden layers are left out.
  ///
  /// - Parameters:
  ///   - document: The document to export.
  ///   - pen: The pen that gives the ink color and width of every stroke.
  /// - Returns: The bytes of the PDF file, or `nil` if the PDF context cannot be created.
  @MainActor
  public static func export(_ document: Document, pen: Pen = Pen()) -> Data? {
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
      draw(page, pdfPage: document.pdfPage(of: page), pen: pen, in: context)
      context.endPDFPage()
    }
    context.closePDF()
    return data as Data
  }

  /// Draws one page the way it appears on screen, without the editing overlays.
  @MainActor
  private static func draw(_ page: Page, pdfPage: CGPDFPage?, pen: Pen, in context: CGContext) {
    if let pdfPage {
      BackgroundRenderer.draw(.plain, size: page.size, in: context)
      PDFBackground.draw(pdfPage, size: page.size, in: context)
    } else {
      BackgroundRenderer.draw(page.background, size: page.size, in: context)
    }
    HighlightRenderer.draw(page.highlights, in: context)
    StrokeRenderer.draw(page.visibleStrokes, pen: pen, in: context)
  }
}
