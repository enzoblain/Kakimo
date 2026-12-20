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
  /// - Parameters:
  ///   - document: The document to export.
  ///   - options: The pages, the paper and the layer behaviour. Defaults to everything.
  /// - Returns: The bytes of the PDF file, or `nil` if the PDF context cannot be created or no
  ///   page is selected.
  @MainActor
  public static func export(_ document: Document, options: ExportOptions = ExportOptions())
    -> Data?
  {
    let indices = options.pageIndices(count: document.pages.count)
    guard !indices.isEmpty else { return nil }
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data) else { return nil }
    var firstBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let context = CGContext(consumer: consumer, mediaBox: &firstBox, nil) else {
      return nil
    }
    for index in indices {
      let page = document.pages[index]
      // Progressive export: one PDF page per visible layer, each with one more layer.
      let visible = page.layers.filter(\.isVisible)
      let steps: [Int?] =
        options.progressiveLayers && visible.count > 1 ? Array(1...visible.count) : [nil]
      for step in steps {
        writePage(
          page, of: document, layers: step.map { Array(visible.prefix($0)) } ?? visible,
          options: options, into: context)
      }
    }
    context.closePDF()
    return data as Data
  }

  /// Writes one PDF page.
  @MainActor
  private static func writePage(
    _ page: Page, of document: Document, layers: [Layer], options: ExportOptions,
    into context: CGContext
  ) {
    var box = CGRect(x: 0, y: 0, width: page.size.width, height: page.size.height)
    let info = [kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)]
    context.beginPDFPage(info as CFDictionary)
    // PDF space has its origin at the bottom left; pages are drawn from the top left.
    context.translateBy(x: 0, y: box.height)
    context.scaleBy(x: 1, y: -1)
    drawContents(page, of: document, layers: layers, background: options.background, in: context)
    context.endPDFPage()
  }

  /// Draws one page the way it appears on screen, without the editing overlays.
  @MainActor
  private static func drawContents(
    _ page: Page, of document: Document, layers: [Layer], background: ExportBackground,
    in context: CGContext
  ) {
    let pdfPage = document.pdfPage(of: page)
    PaperExport.draw(page, pdfPage: pdfPage, background: background, in: context)
    HighlightRenderer.draw(page.highlights, in: context)
    ImageRenderer.draw(page.images, source: document.image(named:), in: context)
    FormulaRenderer.draw(page.formulas, source: document.formulaPage(named:), in: context)
    StrokeRenderer.draw(
      layers.flatMap(\.strokes), in: context,
      whiteout: page.background.whiteoutColor(showsPDF: pdfPage != nil))
    TextRenderer.draw(page.textBoxes, in: context)
    ObjectLink.addAnnotations(
      images: page.images, textBoxes: page.textBoxes, pageHeight: page.size.height,
      in: context)
  }
}
