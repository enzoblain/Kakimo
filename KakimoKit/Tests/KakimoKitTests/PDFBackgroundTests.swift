import CoreGraphics
import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct PDFBackgroundTests {
  /// A PDF with `count` pages; the second is A5, the others Letter.
  private func makePDF(pageCount: Int) throws -> Data {
    let data = NSMutableData()
    let consumer = try #require(CGDataConsumer(data: data))
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    for number in 0..<pageCount {
      var pageBox = number == 1 ? CGRect(x: 0, y: 0, width: 420, height: 595) : box
      let info: [CFString: Any] = [
        kCGPDFContextMediaBox: Data(bytes: &pageBox, count: MemoryLayout<CGRect>.size)
      ]
      context.beginPDFPage(info as CFDictionary)
      context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
      context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
      context.endPDFPage()
    }
    context.closePDF()
    return data as Data
  }

  @Test func opensOnePagePerPDFPageSizedLikeIt() throws {
    let document = try Document(pdf: try makePDF(pageCount: 3))
    #expect(document.pages.count == 3)
    #expect(document.pages[0].size == .letter)
    #expect(document.pages[1].size == PageSize(width: 420, height: 595))
    #expect(document.pages[2].pdf == PDFPageReference(attachment: "background.pdf", index: 2))
    #expect(document.attachments.keys.contains("background.pdf"))
  }

  @Test func contentsOfAPDFNeedNoActor() throws {
    // A nonisolated function: it only compiles if reading a PDF needs no actor.
    func read(_ pdf: Data) throws -> DocumentContents { try DocumentContents(pdf: pdf) }
    #expect(try read(try makePDF(pageCount: 2)).pages.count == 2)
  }

  @Test func refusesWhatIsNotAPDF() {
    #expect(throws: DocumentFormatError.notAPDF) { try Document(pdf: Data("hello".utf8)) }
  }

  @Test func storesThePDFInThePackageAndReadsItBack() throws {
    let pdf = try makePDF(pageCount: 3)
    let document = try Document(pdf: pdf)
    let reopened = try Document(fileWrapper: document.fileWrapper())
    #expect(reopened.attachments["background.pdf"] == pdf)
    #expect(reopened.pages.map(\.pdf) == document.pages.map(\.pdf))
    #expect(reopened.pages.map(\.size) == document.pages.map(\.size))
    #expect(reopened.pdfPage(of: reopened.pages[2]) != nil)
  }

  @Test func aPlainPageHasNoPDFPage() {
    let document = Document()
    #expect(document.pdfPage(of: document.pages[0]) == nil)
  }

  @Test func duplicatingAPageKeepsItsPDFPage() throws {
    let document = try Document(pdf: try makePDF(pageCount: 2))
    let copy = try #require(document.duplicatePage(at: 1))
    #expect(copy.pdf == document.pages[1].pdf)
  }

  @Test func aMissingAttachmentLeavesTheReferenceAndNoPage() throws {
    let document = try Document(pdf: try makePDF(pageCount: 2))
    document.attachments = [:]
    #expect(document.pdfPage(of: document.pages[0]) == nil)
    #expect(document.pages[0].pdf != nil)
  }

  @Test func rendersThePDFPageUnderTheStrokes() throws {
    let document = try Document(pdf: try makePDF(pageCount: 1))
    let page = try #require(document.pdfPage(of: document.pages[0]))
    let size = document.pages[0].size
    let context = try #require(
      CGContext(
        data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    // Match the top-left orientation the views draw in.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
    PDFBackground.draw(page, size: size, in: context)
    let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
    // The red square is at the PDF's bottom left; memory rows run from the page's top.
    func pixel(x: Int, y: Int) -> [UInt8] {
      let offset = y * context.bytesPerRow + x * 4
      return [pixels[offset], pixels[offset + 1], pixels[offset + 2]]
    }
    #expect(pixel(x: 10, y: 10) == [255, 255, 255])
    // Color management shifts pure red slightly, so compare channels loosely.
    let red = pixel(x: 10, y: Int(size.height) - 10)
    #expect(red[0] > 200 && red[1] < 80 && red[2] < 80)
  }

  @Test func a200PageDocumentOpensAndSavesQuickly() throws {
    let pdf = try makePDF(pageCount: 200)
    let clock = ContinuousClock()
    let elapsed = try clock.measure {
      let document = try Document(pdf: pdf)
      _ = try document.fileWrapper()
      #expect(document.pages.count == 200)
    }
    #expect(elapsed < .seconds(5))
  }
}
