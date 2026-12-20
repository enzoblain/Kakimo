import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import KakimoKit

@MainActor
struct ObjectParityTests {
  private func png(width: Int, height: Int) throws -> Data {
    let context = try #require(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
  }

  @Test func rotatedBoundsHoldTheTurnedRectangle() {
    let rect = CGRect(x: 0, y: 0, width: 100, height: 20)
    let turned = rect.rotatedBounds(by: .pi / 2)
    #expect(abs(turned.width - 20) < 1e-9)
    #expect(abs(turned.height - 100) < 1e-9)
    #expect(abs(turned.midX - 50) < 1e-9 && abs(turned.midY - 10) < 1e-9)
    #expect(rect.rotatedBounds(by: 0) == rect)
  }

  @Test func rotatingASelectionTurnsPicturesTextAndFormulas() throws {
    let document = Document()
    let page = document.pages[0]
    let placed = try #require(document.insertImage(data: try png(width: 40, height: 20), on: page))
    let box = TextBox(text: "turn", x: 10, y: 10)
    page.add(box)
    page.select([], objects: [.image(placed.id), .textBox(box.id)])
    #expect(page.rotateSelection(by: .pi / 4))
    #expect(abs(page.images[0].angle - .pi / 4) < 1e-9)
    #expect(abs(page.textBoxes[0].angle - .pi / 4) < 1e-9)
    #expect(page.rotateSelection(by: .pi / 4))
    #expect(abs(page.images[0].angle - .pi / 2) < 1e-9)
  }

  @Test func angleItalicAndJustifySurviveSaving() throws {
    let document = Document()
    let page = document.pages[0]
    let placed = try #require(document.insertImage(data: try png(width: 40, height: 20), on: page))
    page.add(TextBox(text: "x", x: 1, y: 2, alignment: .justified, isItalic: true, angle: 0.5))
    page.select([], objects: [.image(placed.id)])
    page.rotateSelection(by: 0.25)
    let loaded = try Document(fileWrapper: try document.fileWrapper())
    let text = try #require(loaded.pages[0].textBoxes.first)
    #expect(text.isItalic && text.angle == 0.5 && text.alignment == .justified)
    #expect(loaded.pages[0].images[0].angle == 0.25)
  }

  @Test func uprightObjectsWriteNoNewKeys() throws {
    let document = Document()
    document.pages[0].add(TextBox(text: "x", x: 1, y: 2))
    let data = try #require(
      try document.fileWrapper().fileWrappers?["document.json"]?.regularFileContents)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("italic") && !text.contains("angle"))
  }

  @Test func draggedAreaMakesThePictureFillItKeepingItsShape() throws {
    let document = Document()
    let page = document.pages[0]
    let area = CGRect(x: 100, y: 100, width: 200, height: 200)
    let placed = try #require(
      document.insertImage(data: try png(width: 40, height: 20), on: page, fitting: area))
    #expect(abs(placed.rect.width - 200) < 1e-9)
    #expect(abs(placed.rect.height - 100) < 1e-9)
    #expect(abs(placed.rect.midX - 200) < 1e-9 && abs(placed.rect.midY - 200) < 1e-9)
  }

  @Test func objectsReorderWithinTheirKind() throws {
    let document = Document()
    let page = document.pages[0]
    let first = TextBox(text: "a", x: 0, y: 0)
    let second = TextBox(text: "b", x: 0, y: 50)
    page.add(first)
    page.add(second)
    page.select([], objects: [.textBox(first.id)])
    #expect(page.reorderSelection(.toFront))
    #expect(page.textBoxes.map(\.id) == [second.id, first.id])
    #expect(page.selectedObjects == [.textBox(first.id)])
  }

  @Test func restylingSelectedTextIsOneUndoStep() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(undoManager: undo)
    let box = TextBox(text: "a", x: 0, y: 0)
    undo.beginUndoGrouping()
    page.add(box)
    undo.endUndoGrouping()
    page.select([], objects: [.textBox(box.id)])
    undo.beginUndoGrouping()
    #expect(
      page.restyleSelectedText {
        $0.isItalic = true; $0.alignment = .justified
      })
    undo.endUndoGrouping()
    #expect(page.textBoxes[0].isItalic)
    undo.undo()
    #expect(!page.textBoxes[0].isItalic)
  }
}
