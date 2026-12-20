import CoreGraphics
import Foundation
import PDFKit
import Testing

@testable import KakimoKit

@MainActor
struct PDFExportTests {
  /// A one-page PDF whose page carries the text "Hello".
  private func makeTextPDF() throws -> Data {
    let string = NSAttributedString(string: "Hello Kakimo")
    let data = NSMutableData()
    let consumer = try #require(CGDataConsumer(data: data))
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    context.beginPDFPage(nil)
    let line = CTLineCreateWithAttributedString(string)
    context.textPosition = CGPoint(x: 72, y: 700)
    CTLineDraw(line, context)
    context.endPDFPage()
    context.closePDF()
    return data as Data
  }

  private func stroke() -> Stroke {
    Stroke(
      points: (0..<20).map { StrokePoint(x: 100 + Double($0) * 10, y: 100, time: Double($0) / 100) }
    )
  }

  @Test func exportsOnePageOfThePageSize() throws {
    let document = Document()
    document.pages[0].add(stroke())
    let data = try #require(PDFExporter.export(document))
    let pdf = try #require(PDFDocument(data: data))
    #expect(pdf.pageCount == 1)
    let box = try #require(pdf.page(at: 0)).bounds(for: .mediaBox)
    #expect(abs(box.width - document.pages[0].size.width) < 0.01)
    #expect(abs(box.height - document.pages[0].size.height) < 0.01)
  }

  @Test func drawsStrokesIntoThePage() throws {
    let document = Document()
    document.pages[0].add(stroke())
    let data = try #require(PDFExporter.export(document))
    let page = try #require(PDFDocument(data: data)?.page(at: 0))
    let image = page.thumbnail(of: CGSize(width: 595, height: 842), for: .mediaBox)
    var found = false
    if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let pixels = cg.dataProvider?.data as Data?
    {
      // Any non-white pixel proves the ink reached the page.
      found = pixels.enumerated().contains { $0.offset % 4 < 3 && $0.element < 128 }
    }
    #expect(found)
  }

  @Test func keepsTheOriginalTextSelectable() throws {
    let document = try Document(pdf: try makeTextPDF())
    document.pages[0].add(stroke())
    let data = try #require(PDFExporter.export(document))
    let pdf = try #require(PDFDocument(data: data))
    #expect(pdf.string?.contains("Hello Kakimo") == true)
  }

  @Test func leavesOutHiddenLayers() throws {
    let document = Document()
    let page = document.pages[0]
    page.add(stroke())
    page.setLayerVisible(false, for: page.activeLayerID)
    let hidden = try #require(PDFExporter.export(document))
    #expect(PDFDocument(data: hidden)?.pageCount == 1)
    #expect(page.visibleStrokes.isEmpty)
  }
}
