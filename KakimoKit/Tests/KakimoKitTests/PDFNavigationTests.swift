import CoreGraphics
import Foundation
import PDFKit
import Testing

@testable import KakimoKit

@MainActor
struct PDFNavigationTests {
  /// A 3-page Letter PDF with "alpha", "beta" and "alpha beta" written on its pages, an
  /// outline (Chapter 1 > Section → page 3), a link on page 1 to page 3 and one to a URL.
  ///
  /// Written by hand: building it with PDFKit's authoring calls loses the outline and the
  /// links from time to time when the document is saved.
  private func makeDocument() throws -> Document {
    var objects: [Int: String] = [
      1: "<< /Type /Catalog /Pages 2 0 R /Outlines 10 0 R >>",
      2: "<< /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 >>",
      3:
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 6 0 R >> >> /Contents 7 0 R /Annots [13 0 R 14 0 R] >>",
      4:
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 6 0 R >> >> /Contents 8 0 R >>",
      5:
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 6 0 R >> >> /Contents 9 0 R >>",
      6: "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
      10: "<< /Type /Outlines /First 11 0 R /Last 11 0 R /Count 2 >>",
      11:
        "<< /Title (Chapter 1) /Parent 10 0 R /First 12 0 R /Last 12 0 R /Count 1 /Dest [3 0 R /Fit] >>",
      12: "<< /Title (Section) /Parent 11 0 R /Dest [5 0 R /Fit] >>",
      13:
        "<< /Type /Annot /Subtype /Link /Rect [72 600 172 620] /Border [0 0 0] /Dest [5 0 R /Fit] >>",
      14:
        "<< /Type /Annot /Subtype /Link /Rect [72 500 172 520] /Border [0 0 0] /A << /S /URI /URI (https://example.com) >> >>",
    ]
    for (number, text) in [(7, "alpha"), (8, "beta"), (9, "alpha beta")] {
      let stream = "BT /F1 24 Tf 72 700 Td (\(text)) Tj ET"
      objects[number] = "<< /Length \(stream.utf8.count) >>\nstream\n\(stream)\nendstream"
    }
    var pdf = "%PDF-1.4\n"
    var offsets: [Int: Int] = [:]
    for number in objects.keys.sorted() {
      offsets[number] = pdf.utf8.count
      pdf += "\(number) 0 obj\n\(objects[number] ?? "")\nendobj\n"
    }
    let xref = pdf.utf8.count
    pdf += "xref\n0 15\n0000000000 65535 f \n"
    for number in 1...14 {
      let offset = offsets[number].map { String(format: "%010d", $0) } ?? "0000000000"
      pdf += "\(offset) 00000 \(offsets[number] == nil ? "f" : "n") \n"
    }
    pdf += "trailer\n<< /Size 15 /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
    return try Document(pdf: Data(pdf.utf8))
  }

  @Test func outlineLeadsToDocumentPages() throws {
    let navigator = try #require(PDFNavigator(document: try makeDocument()))
    let outline = navigator.outline
    #expect(outline.map(\.title) == ["Chapter 1"])
    #expect(outline[0].children?.map(\.title) == ["Section"])
    #expect(outline[0].children?[0].page == 2)
  }

  @Test func outlineFollowsReorderedPages() throws {
    let document = try makeDocument()
    let navigator = try #require(PDFNavigator(document: document))
    document.movePage(from: 2, to: 0)
    #expect(navigator.outline[0].children?[0].page == 0)
  }

  @Test func linksCarryPageCoordinatesAndTargets() throws {
    let navigator = try #require(PDFNavigator(document: try makeDocument()))
    let links = navigator.links(onPage: 0)
    try #require(links.count == 2)
    #expect(links[0].target == .page(2))
    // PDF y 600...620 on a 792-high page is 172...192 from the top.
    #expect(links[0].rect == CGRect(x: 72, y: 172, width: 100, height: 20))
    #expect(links.last?.target == .url(URL(string: "https://example.com")!))
    #expect(navigator.links(onPage: 1).isEmpty)
  }

  @Test func searchFindsEveryMatchWithItsArea() throws {
    let navigator = try #require(PDFNavigator(document: try makeDocument()))
    let hits = navigator.search("ALPHA")
    #expect(hits.map(\.page) == [0, 2])
    let rect = try #require(hits.first?.rects.first)
    #expect(rect.minX >= 70 && rect.minY > 50 && rect.minY < 120)
    #expect(navigator.search("beta").count == 2)
    #expect(navigator.search("  ").isEmpty)
    #expect(navigator.search("gamma").isEmpty)
  }

  @Test func hasNoNavigatorWithoutAPDF() {
    #expect(PDFNavigator(document: Document()) == nil)
  }

  @Test func historyReturnsToTheLeftPages() {
    let pages = Array("abcdefghij")
    var history = PageHistory<Character>()
    #expect(!history.canGoBack(among: pages))
    history.record(leaving: "a", for: "f")
    history.record(leaving: "f", for: "f")
    history.record(leaving: "f", for: "j")
    #expect(history.canGoBack(among: pages))
    #expect(history.goBack(among: pages) == 5)
    #expect(history.goBack(among: pages) == 0)
    #expect(history.goBack(among: pages) == nil)
  }

  @Test func historyFollowsMovedPagesAndSkipsDeletedOnes() {
    var history = PageHistory<Character>()
    history.record(leaving: "a", for: "c")
    history.record(leaving: "c", for: "d")
    // "c" was deleted and "a" moved to the end.
    let pages = Array("bda")
    #expect(history.canGoBack(among: pages))
    #expect(history.goBack(among: pages) == 2)
    #expect(!history.canGoBack(among: pages))
    #expect(!PageHistory<Character>().canGoBack(among: pages))
  }

  @Test func historyWithOnlyDeletedPagesCannotGoBack() {
    var history = PageHistory<Character>()
    history.record(leaving: "a", for: "b")
    #expect(!history.canGoBack(among: ["b"]))
    #expect(history.goBack(among: ["b"]) == nil)
  }
}
