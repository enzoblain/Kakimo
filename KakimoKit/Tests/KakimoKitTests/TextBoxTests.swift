import Foundation
import PDFKit
import Testing

@testable import KakimoKit

@MainActor
struct TextBoxTests {
  private func box() -> TextBox {
    TextBox(
      text: "Hello Kakimo", x: 72, y: 100, width: 300, fontName: "Times New Roman", size: 20,
      isBold: true, alignment: .center, color: [1, 0, 0, 1])
  }

  @Test func clampsTinyValues() {
    let tiny = TextBox(x: 0, y: 0, width: 1, size: 0)
    #expect(tiny.width == 10)
    #expect(tiny.size == 1)
  }

  @Test func heightGrowsWithTheTextAndShrinksWithTheWidth() {
    let short = TextBox(text: "one", x: 0, y: 0, width: 200)
    let lines = TextBox(text: "one\ntwo\nthree", x: 0, y: 0, width: 200)
    let narrow = TextBox(text: String(repeating: "word ", count: 30), x: 0, y: 0, width: 60)
    #expect(lines.bounds.height > short.bounds.height * 2)
    #expect(narrow.bounds.height > short.bounds.height * 3)
    #expect(TextBox(x: 0, y: 0).bounds.height > 0)
  }

  @Test func editsAreUndoable() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(undoManager: undo)
    var text = box()
    undo.beginUndoGrouping()
    page.add(text)
    undo.endUndoGrouping()
    text.text = "Changed"
    undo.beginUndoGrouping()
    #expect(page.update(text))
    undo.endUndoGrouping()
    #expect(page.textBoxes.first?.text == "Changed")
    undo.undo()
    #expect(page.textBoxes.first?.text == "Hello Kakimo")
    undo.undo()
    #expect(page.textBoxes.isEmpty)
    #expect(!page.removeTextBox(text.id))
  }

  @Test func savesAndReloads() throws {
    let document = Document()
    document.pages[0].add(box())
    let reopened = try Document(fileWrapper: document.fileWrapper())
    #expect(reopened.pages[0].textBoxes == document.pages[0].textBoxes)
  }

  @Test func duplicatedPageKeepsItsText() throws {
    let document = Document()
    document.pages[0].add(box())
    let copy = try #require(document.duplicatePage(at: 0))
    #expect(copy.textBoxes == document.pages[0].textBoxes)
  }

  @Test func exportsToPDFAsText() throws {
    let document = Document()
    document.pages[0].add(box())
    let data = try #require(PDFExporter.export(document))
    let pdf = try #require(PDFDocument(data: data))
    #expect(pdf.string?.contains("Hello Kakimo") == true)
  }
}

@MainActor
struct TextEditTests {
  @Test func typingIsSavedAndTheWholeEditIsOneUndoStep() throws {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(undoManager: undo)
    var box = TextBox(text: "H", x: 0, y: 0)
    undo.beginUndoGrouping()
    page.previewTextBox(box)
    undo.endUndoGrouping()
    // The first keystroke registers the edit, which is what marks the document edited.
    #expect(undo.canUndo)
    box.text = "Hello"
    undo.beginUndoGrouping()
    page.previewTextBox(box)
    page.commitText(box, replacing: nil)
    undo.endUndoGrouping()
    #expect(page.textBoxes.map(\.text) == ["Hello"])
    undo.undo()
    undo.undo()
    #expect(page.textBoxes.isEmpty)
    #expect(!undo.canUndo)
    undo.redo()
    #expect(page.textBoxes.map(\.text) == ["Hello"])
  }

  @Test func aStyleChangeAloneIsRecordedOnCommit() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let original = TextBox(text: "Hi", x: 0, y: 0)
    let page = Page(layers: [], textBoxes: [original], undoManager: undo)
    var box = original
    box.isBold = true
    undo.beginUndoGrouping()
    page.commitText(box, replacing: original)
    undo.endUndoGrouping()
    #expect(page.textBoxes.first?.isBold == true)
    undo.undo()
    #expect(page.textBoxes == [original])
  }
}
