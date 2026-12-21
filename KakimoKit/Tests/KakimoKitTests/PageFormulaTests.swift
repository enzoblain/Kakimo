import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import KakimoKit

@MainActor
struct PageFormulaTests {
  /// Renders without TeX, as a Mac without a TeX distribution does.
  private func render(_ source: String, color: [Double] = [1, 0, 0, 1]) async throws
    -> LaTeXRendering
  {
    try await LaTeXRenderer(engine: nil).render(source, fontSize: 18, color: color)
  }

  @Test func insertStoresThePDFAndPlacesTheFormula() async throws {
    let document = Document()
    let page = document.pages[0]
    let rendering = try await render("x^2")
    let placed = document.insertFormula(
      rendering, source: "x^2", packages: [], color: [1, 0, 0, 1], fontSize: 18, on: page,
      at: CGPoint(x: 200, y: 200))
    #expect(page.formulas == [placed])
    #expect(document.attachments[placed.attachment] == rendering.pdfData)
    #expect(placed.rect.size == rendering.size)
    // As in Xournal++, the click is the formula's top-left corner.
    #expect(placed.rect.origin == CGPoint(x: 200, y: 200))
    #expect(document.formulaPage(named: placed.attachment) != nil)
  }

  @Test func aFormulaIsCenteredWithoutAClickAndStaysOnThePage() async throws {
    let document = Document()
    let page = document.pages[0]
    let rendering = try await render("\\frac{a}{b}+c")
    let centered = document.insertFormula(
      rendering, source: "x", packages: [], color: [0, 0, 0, 1], fontSize: 18, on: page)
    #expect(abs(centered.rect.midX - page.size.width / 2) < 0.001)
    #expect(abs(centered.rect.midY - page.size.height / 2) < 0.001)
    // A click near the bottom-right corner keeps the formula whole on the page.
    let corner = document.insertFormula(
      rendering, source: "x", packages: [], color: [0, 0, 0, 1], fontSize: 18, on: page,
      at: CGPoint(x: page.size.width - 1, y: page.size.height - 1))
    #expect(abs(corner.rect.maxX - page.size.width) < 0.001)
    #expect(abs(corner.rect.maxY - page.size.height) < 0.001)
  }

  @Test func editingKeepsTheCornerAndUndoRestoresTheFormula() async throws {
    let document = Document()
    let manager = UndoManager()
    manager.groupsByEvent = false
    document.undoManager = manager
    let page = document.pages[0]
    let first = try await render("x")
    manager.beginUndoGrouping()
    let placed = document.insertFormula(
      first, source: "x", packages: [], color: [1, 0, 0, 1], fontSize: 18, on: page,
      at: CGPoint(x: 120, y: 340))
    manager.endUndoGrouping()
    let second = try await render("\\frac{a}{b}+c")
    manager.beginUndoGrouping()
    #expect(
      document.updateFormula(
        placed.id, with: second, source: "\\frac{a}{b}+c", packages: ["mathtools"],
        color: [0, 0, 1, 1], fontSize: 24, on: page))
    manager.endUndoGrouping()
    let edited = try #require(page.formulas.first)
    #expect(edited.id == placed.id)
    #expect(edited.rect.origin == CGPoint(x: 120, y: 340))
    #expect(edited.rect.size == second.size)
    #expect(edited.source == "\\frac{a}{b}+c" && edited.packages == ["mathtools"])
    manager.undo()
    #expect(page.formulas == [placed])
    manager.redo()
    #expect(page.formulas == [edited])
  }

  @Test func addAndRemoveAreUndoable() async throws {
    let document = Document()
    let manager = UndoManager()
    document.undoManager = manager
    let page = document.pages[0]
    let placed = document.insertFormula(
      try await render("x"), source: "x", packages: [], color: [0, 0, 0, 1], fontSize: 18,
      on: page)
    manager.undo()
    #expect(page.formulas.isEmpty)
    manager.redo()
    #expect(page.removeFormula(placed.id))
    #expect(page.formulas.isEmpty)
    manager.undo()
    #expect(page.formulas == [placed])
    #expect(!page.removeFormula(UUID()))
  }

  @Test func theDocumentReopensWithoutTeX() async throws {
    let document = Document()
    let page = document.pages[0]
    let placed = document.insertFormula(
      try await render("\\alpha+\\beta"), source: "\\alpha+\\beta", packages: ["mathtools"],
      color: [0, 0.5, 0, 1], fontSize: 20, on: page)
    let reopened = try Document(fileWrapper: try document.fileWrapper())
    #expect(reopened.pages[0].formulas == [placed])
    #expect(reopened.formulaPage(named: placed.attachment) != nil)
  }

  @Test func duplicatedPagesKeepTheirFormulas() async throws {
    let document = Document()
    let placed = document.insertFormula(
      try await render("x"), source: "x", packages: [], color: [0, 0, 0, 1], fontSize: 18,
      on: document.pages[0])
    let copy = try #require(document.duplicatePage(at: 0))
    #expect(copy.formulas == [placed])
  }

  @Test func aMalformedFormulaIsCorrupted() {
    let valid = DocumentFile.LatexFile(
      id: UUID(), source: "x", packages: [], rect: [0, 0, 10, 10], color: [0, 0, 0, 1],
      fontSize: 12, attachment: "formula-a.pdf")
    #expect(throws: Never.self) { try valid.formula() }
    var badRect = valid
    badRect.rect = [0, 0, 0, 10]
    #expect(throws: DocumentFormatError.self) { try badRect.formula() }
    var badName = valid
    badName.attachment = ".hidden.pdf"
    #expect(throws: DocumentFormatError.self) { try badName.formula() }
    var badColor = valid
    badColor.color = [0, 0]
    #expect(throws: DocumentFormatError.self) { try badColor.formula() }
  }

  @Test func exportsDrawTheCachedFormulaWithoutTeX() async throws {
    let document = Document()
    let page = document.pages[0]
    let placed = document.insertFormula(
      try await render("\\int_0^1 x\\,dx"), source: "\\int_0^1 x\\,dx", packages: [],
      color: [1, 0, 0, 1], fontSize: 40, on: page, at: CGPoint(x: 60, y: 80))
    let blank = Document()
    let pdf = try #require(PDFExporter.export(document))
    let empty = try #require(PDFExporter.export(blank))
    #expect(pdf.count > empty.count)

    let data = try #require(
      ImageExporter.png(
        of: page, scale: 1, images: document.image(named:),
        formulas: document.formulaPage(named:)))
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try #require(
      CGContext(
        data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    var reddish = 0
    for y in Int(placed.rect.minY)..<Int(placed.rect.maxY) {
      for x in Int(placed.rect.minX)..<Int(placed.rect.maxX) {
        let i = (y * image.width + x) * 4
        if pixels[i] > 200 && pixels[i + 1] < 120 && pixels[i + 2] < 120 { reddish += 1 }
      }
    }
    #expect(reddish > 20)
    #expect(Array(pixels[0..<3]) == [255, 255, 255])
  }
}
