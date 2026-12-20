import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import KakimoKit

@MainActor
struct PageImageTests {
  /// A solid red PNG of the given pixel size.
  private func png(width: Int, height: Int) throws -> Data {
    let context = try #require(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
  }

  @Test func insertKeepsTheBytesInAnAttachmentAndPlacesTheImage() throws {
    let document = Document()
    let page = document.pages[0]
    let data = try png(width: 100, height: 50)
    let placed = try #require(document.insertImage(data: data, on: page))
    #expect(document.attachments[placed.attachment] == data)
    #expect(placed.attachment.hasSuffix(".png"))
    #expect(page.images == [placed])
    #expect(placed.rect.size == CGSize(width: 100, height: 50))
    #expect(abs(placed.rect.midX - page.size.width / 2) < 0.001)
  }

  @Test func aLargePictureIsShrunkToFitThePageButKeepsItsPixels() throws {
    let document = Document()
    let page = document.pages[0]
    let data = try png(width: 4000, height: 2000)
    let placed = try #require(document.insertImage(data: data, on: page))
    #expect(placed.rect.width <= page.size.width)
    #expect(abs(placed.rect.width / placed.rect.height - 2) < 0.001)
    #expect(document.attachments[placed.attachment] == data)
  }

  @Test func insertStaysInsideThePageWhenDroppedAtTheEdge() throws {
    let document = Document()
    let page = document.pages[0]
    let placed = try #require(
      document.insertImage(
        data: try png(width: 100, height: 100), on: page, centeredAt: CGPoint(x: -50, y: 5000)))
    #expect(placed.rect.minX == 0)
    #expect(abs(placed.rect.maxY - page.size.height) < 0.001)
  }

  @Test func dataThatIsNotAPictureIsRefused() {
    let document = Document()
    let page = document.pages[0]
    #expect(document.insertImage(data: Data("nope".utf8), on: page) == nil)
    #expect(page.images.isEmpty)
    #expect(document.attachments.isEmpty)
  }

  @Test func resizeAndInsertUndo() throws {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let document = Document(undoManager: manager)
    let page = document.pages[0]
    manager.beginUndoGrouping()
    let placed = try #require(document.insertImage(data: try png(width: 10, height: 10), on: page))
    manager.endUndoGrouping()
    manager.beginUndoGrouping()
    #expect(page.setImageRect(CGRect(x: 1, y: 2, width: 300, height: 0), for: placed.id))
    manager.endUndoGrouping()
    #expect(page.images[0].rect.height == ImageRenderer.minimumSide)
    manager.undo()
    #expect(page.images[0].rect == placed.rect)
    manager.undo()
    #expect(page.images.isEmpty)
    manager.redo()
    #expect(page.images == [placed])
  }

  @Test func removeImage() throws {
    let document = Document()
    let page = document.pages[0]
    let placed = try #require(document.insertImage(data: try png(width: 10, height: 10), on: page))
    #expect(page.removeImage(placed.id))
    #expect(!page.removeImage(placed.id))
    #expect(page.images.isEmpty)
  }

  @Test func imagesSurviveSavingAndOpening() throws {
    let document = Document()
    let page = document.pages[0]
    let data = try png(width: 64, height: 32)
    let placed = try #require(document.insertImage(data: data, on: page))
    let reopened = try Document(fileWrapper: try document.fileWrapper())
    #expect(reopened.pages[0].images == [placed])
    #expect(reopened.attachments[placed.attachment] == data)
    #expect(reopened.image(named: placed.attachment)?.width == 64)
  }

  @Test func duplicatedPagesKeepTheirImages() throws {
    let document = Document()
    let placed = try #require(
      document.insertImage(data: try png(width: 10, height: 10), on: document.pages[0]))
    let copy = try #require(document.duplicatePage(at: 0))
    #expect(copy.images == [placed])
  }

  @Test func aMalformedImageIsCorrupted() throws {
    let file = DocumentFile.ImageFile(id: UUID(), attachment: "a.png", rect: [0, 0, 0, 10])
    #expect(throws: DocumentFormatError.self) { try file.image() }
    let hidden = DocumentFile.ImageFile(id: UUID(), attachment: ".a.png", rect: [0, 0, 1, 1])
    #expect(throws: DocumentFormatError.self) { try hidden.image() }
  }

  @Test func pdfExportKeepsTheFullResolution() throws {
    let document = Document()
    _ = try #require(
      document.insertImage(data: try png(width: 3000, height: 2000), on: document.pages[0]))
    let pdf = try #require(PDFExporter.export(document))
    #expect(String(decoding: pdf, as: UTF8.self).contains("/Width 3000"))
  }

  @Test func pngExportDrawsTheImageUpright() throws {
    let document = Document()
    let page = document.pages[0]
    let placed = try #require(
      document.insertImage(
        data: try png(width: 40, height: 40), on: page, centeredAt: CGPoint(x: 100, y: 100)))
    let data = try #require(
      ImageExporter.png(of: page, scale: 1, images: document.image(named:)))
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try #require(
      CGContext(
        data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let inside = (Int(placed.rect.midY) * image.width + Int(placed.rect.midX)) * 4
    #expect(pixels[inside] > 250 && pixels[inside + 1] < 80 && pixels[inside + 2] < 10)
    #expect(Array(pixels[0..<3]) == [255, 255, 255])
  }

  @Test func draggingACornerKeepsTheOppositeOneAndTheShape() {
    let image = PageImage(
      attachment: "a.png", rect: CGRect(x: 100, y: 100, width: 200, height: 100))
    let grown = image.rect(
      dragging: .bottomRight, to: CGPoint(x: 500, y: 150), keepsAspectRatio: true)
    #expect(grown == CGRect(x: 100, y: 100, width: 400, height: 200))
    let stretched = image.rect(
      dragging: .topLeft, to: CGPoint(x: 50, y: 90), keepsAspectRatio: false)
    #expect(stretched == CGRect(x: 50, y: 90, width: 250, height: 110))
  }

  @Test func draggingACornerPastTheOppositeOneDoesNotFlip() {
    let image = PageImage(
      attachment: "a.png", rect: CGRect(x: 100, y: 100, width: 200, height: 100))
    let rect = image.rect(dragging: .bottomRight, to: CGPoint(x: 0, y: 0), keepsAspectRatio: false)
    #expect(rect.origin == CGPoint(x: 100, y: 100))
    #expect(rect.width == ImageRenderer.minimumSide && rect.height == ImageRenderer.minimumSide)
  }

  @Test func cornerHitTesting() {
    let image = PageImage(attachment: "a.png", rect: CGRect(x: 10, y: 10, width: 100, height: 50))
    #expect(image.corner(at: CGPoint(x: 108, y: 58), tolerance: 5) == .bottomRight)
    #expect(image.corner(at: CGPoint(x: 60, y: 30), tolerance: 5) == nil)
  }
}
