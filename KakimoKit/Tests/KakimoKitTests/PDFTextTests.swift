import CoreGraphics
import CoreText
import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct PDFTextTests {
  /// A one-page Letter PDF with "Hello Kakimo" in 24 pt at the PDF point (72, 700), so about
  /// 92 points under the page's top.
  private func makeTextPDF() throws -> Data {
    let data = NSMutableData()
    let consumer = try #require(CGDataConsumer(data: data))
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    context.beginPDFPage(nil)
    let font = CTFontCreateWithName("Helvetica" as CFString, 24, nil)
    let text = NSAttributedString(string: "Hello Kakimo", attributes: [.font: font])
    context.textPosition = CGPoint(x: 72, y: 700)
    CTLineDraw(CTLineCreateWithAttributedString(text), context)
    context.endPDFPage()
    context.closePDF()
    return data as Data
  }

  @Test func selectsTheTextUnderADrag() throws {
    let document = try Document(pdf: try makeTextPDF())
    let selection = try #require(
      document.selectText(
        on: document.pages[0], from: CGPoint(x: 60, y: 85), to: CGPoint(x: 400, y: 100)))
    #expect(selection.text == "Hello Kakimo")
    let rect = try #require(selection.rects.first)
    // Page coordinates: the line sits near the top, 72 points from the left.
    #expect(rect.minX > 60 && rect.minX < 80)
    #expect(rect.midY > 80 && rect.midY < 105)
  }

  @Test func selectsNothingOverBlankPaper() throws {
    let document = try Document(pdf: try makeTextPDF())
    #expect(
      document.selectText(
        on: document.pages[0], from: CGPoint(x: 300, y: 600), to: CGPoint(x: 400, y: 700)) == nil)
  }

  @Test func aPageWithoutPDFHasNoText() {
    let document = Document()
    #expect(
      document.selectText(on: document.pages[0], from: .zero, to: CGPoint(x: 100, y: 100)) == nil)
  }

  @Test func highlightsUndoAndRedo() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(layers: [], undoManager: undo)
    let highlight = Highlight(rects: [CGRect(x: 1, y: 2, width: 30, height: 10)])
    undo.beginUndoGrouping()
    page.add(highlight)
    undo.endUndoGrouping()
    #expect(page.highlights == [highlight])
    undo.undo()
    #expect(page.highlights.isEmpty)
    undo.redo()
    #expect(page.highlights == [highlight])
    undo.beginUndoGrouping()
    #expect(page.removeHighlight(highlight.id))
    undo.endUndoGrouping()
    #expect(!page.removeHighlight(highlight.id))
    undo.undo()
    #expect(page.highlights == [highlight])
  }

  @Test func highlightsAreSavedWithThePage() throws {
    let document = try Document(pdf: try makeTextPDF())
    let highlight = Highlight(
      rects: [CGRect(x: 72, y: 70, width: 140, height: 28)], color: [1, 0.5, 0, 0.8])
    document.pages[0].add(highlight)
    let reopened = try Document(fileWrapper: try document.fileWrapper())
    #expect(reopened.pages[0].highlights == [highlight])
    let copy = try #require(document.duplicatePage(at: 0))
    #expect(copy.highlights == [highlight])
  }

  @Test func refusesAMalformedHighlight() throws {
    let json = """
      {"format":"kakimo","version":4,"pages":[{"width":100,"height":50,"background":\
      {"style":"plain","paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10},\
      "activeLayer":"00000000-0000-0000-0000-000000000001","layers":[{"id":\
      "00000000-0000-0000-0000-000000000001","name":"L","visible":true,"strokes":[]}],\
      "highlights":[{"id":"00000000-0000-0000-0000-000000000002","rects":[[1,2,3]],\
      "color":[1,1,0,1]}]}]}
      """
    let root = FileWrapper(directoryWithFileWrappers: [
      "document.json": FileWrapper(regularFileWithContents: Data(json.utf8))
    ])
    #expect(throws: DocumentFormatError.self) { try DocumentContents(fileWrapper: root) }
  }
}

@MainActor
struct PDFToolsTests {
  private func makeTextPDF(_ lines: [String]) throws -> Data {
    let data = NSMutableData()
    let consumer = try #require(CGDataConsumer(data: data))
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    context.beginPDFPage(nil)
    let font = CTFontCreateWithName("Helvetica" as CFString, 24, nil)
    for (index, line) in lines.enumerated() {
      let text = NSAttributedString(string: line, attributes: [.font: font])
      context.textPosition = CGPoint(x: 72, y: 700 - Double(index) * 40)
      CTLineDraw(CTLineCreateWithAttributedString(text), context)
    }
    context.endPDFPage()
    context.closePDF()
    return data as Data
  }

  @Test func aDoubleClickSelectsAWordAndATripleClickALine() throws {
    let document = try Document(pdf: try makeTextPDF(["Hello Kakimo"]))
    let page = document.pages[0]
    let word = try #require(document.selectText(on: page, at: CGPoint(x: 90, y: 92), unit: .word))
    #expect(word.text == "Hello")
    let line = try #require(document.selectText(on: page, at: CGPoint(x: 90, y: 92), unit: .line))
    #expect(line.text == "Hello Kakimo")
    #expect(document.selectText(on: page, at: CGPoint(x: 300, y: 600), unit: .word) == nil)
  }

  @Test func aRectangleSelectsTheLinesItCrosses() throws {
    let document = try Document(pdf: try makeTextPDF(["Hello Kakimo", "Second line"]))
    let page = document.pages[0]
    let both = try #require(
      document.selectText(
        on: page, from: CGPoint(x: 60, y: 70), to: CGPoint(x: 300, y: 150), rectangle: true))
    #expect(both.rects.count == 2)
    #expect(both.text.contains("Hello") && both.text.contains("Second"))
  }

  @Test func marksAreOrdinaryStrokesInOneUndoStep() throws {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(undoManager: undo)
    let rects = [
      CGRect(x: 10, y: 20, width: 100, height: 12), CGRect(x: 10, y: 40, width: 80, height: 12),
    ]
    let highlights = TextMarkup.highlight.strokes(for: rects, pen: .highlighter)
    #expect(highlights.count == 2)
    #expect(highlights.allSatisfy { $0.pen.kind == .highlighter && $0.pen.width == 12 })
    let underline = try #require(TextMarkup.underline.strokes(for: rects, pen: .standard).first)
    #expect(underline.pen.kind == .pen && underline.points.allSatisfy { $0.y > 20 + 6 })
    let strike = try #require(TextMarkup.strikethrough.strokes(for: rects, pen: .standard).first)
    #expect(strike.points.allSatisfy { $0.y == 26 })
    undo.beginUndoGrouping()
    page.add(highlights)
    undo.endUndoGrouping()
    #expect(page.strokes.count == 2)
    undo.undo()
    #expect(page.strokes.isEmpty)
  }

  @Test func appendingAPDFAddsItsPagesAndUndoes() throws {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let document = Document(undoManager: undo)
    undo.beginUndoGrouping()
    let count = try document.appendPDF(try makeTextPDF(["One"]))
    undo.endUndoGrouping()
    #expect(count == 1 && document.pages.count == 2)
    #expect(document.pages[1].pdf?.attachment == "appended-1.pdf")
    #expect(document.pdfPage(of: document.pages[1]) != nil)
    undo.beginUndoGrouping()
    _ = try document.appendPDF(try makeTextPDF(["Two"]))
    undo.endUndoGrouping()
    #expect(document.pages.last?.pdf?.attachment == "appended-2.pdf")
    undo.undo()
    #expect(document.pages.count == 2)
    #expect(throws: DocumentFormatError.notAPDF) { try document.appendPDF(Data([1, 2, 3])) }
  }
}
