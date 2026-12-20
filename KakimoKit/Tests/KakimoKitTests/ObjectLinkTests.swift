import CoreGraphics
import Foundation
import PDFKit
import Testing

@testable import KakimoKit

@MainActor
struct ObjectLinkTests {
  @Test func normalizesTypedAddresses() {
    #expect(ObjectLink.normalized("  example.com/a ") == "https://example.com/a")
    #expect(ObjectLink.normalized("http://example.com") == "http://example.com")
    #expect(ObjectLink.normalized("mailto:me@example.com") == "mailto:me@example.com")
    #expect(ObjectLink.normalized("localhost:8080") == "https://localhost:8080")
  }

  @Test func refusesUnsafeOrEmptyAddresses() {
    #expect(ObjectLink.normalized("") == nil)
    #expect(ObjectLink.normalized("   ") == nil)
    #expect(ObjectLink.normalized("file:///etc/passwd") == nil)
    #expect(ObjectLink.normalized("javascript:alert(1)") == nil)
    #expect(ObjectLink.normalized("https://") == nil)
  }

  @Test func settingAnImageLinkIsOneUndoStep() throws {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(undoManager: undo)
    let image = PageImage(attachment: "a.png", rect: CGRect(x: 10, y: 10, width: 50, height: 50))
    undo.beginUndoGrouping()
    page.add(image)
    undo.endUndoGrouping()
    undo.beginUndoGrouping()
    #expect(page.setImageLink("example.com", for: image.id))
    undo.endUndoGrouping()
    #expect(page.images[0].link == "https://example.com")
    #expect(!page.setImageLink("file:///x", for: image.id))
    #expect(!page.setImageLink("example.com", for: image.id))
    undo.undo()
    #expect(page.images[0].link == nil)
    undo.redo()
    #expect(page.images[0].link == "https://example.com")
    undo.beginUndoGrouping()
    #expect(page.setImageLink(nil, for: image.id))
    undo.endUndoGrouping()
    #expect(page.images[0].link == nil)
  }

  private func linked() -> DocumentContents {
    let image = PageImage(
      attachment: "a.png", rect: CGRect(x: 10, y: 10, width: 50, height: 50),
      link: "https://example.com")
    let box = TextBox(text: "Hello", x: 100, y: 200, link: "mailto:me@example.com")
    return DocumentContents(
      pages: [.init(textBoxes: [box], images: [image])], attachments: ["a.png": Data([1])])
  }

  @Test func linksSurviveSaving() throws {
    let original = linked()
    let reloaded = try DocumentContents(fileWrapper: original.fileWrapper())
    #expect(reloaded == original)
    #expect(reloaded.pages[0].images[0].link == "https://example.com")
    #expect(reloaded.pages[0].textBoxes[0].link == "mailto:me@example.com")
  }

  @Test func exportsToPDFAsLinkAnnotations() throws {
    let document = Document()
    let image = PageImage(
      attachment: "a.png", rect: CGRect(x: 10, y: 20, width: 50, height: 40),
      link: "https://example.com")
    document.pages[0].add(image)
    document.pages[0].add(TextBox(text: "Hi", x: 100, y: 200, link: "https://kakimo.test"))
    let data = try #require(PDFExporter.export(document))
    let page = try #require(PDFDocument(data: data)?.page(at: 0))
    let links = page.annotations.filter { $0.url != nil }
    #expect(Set(links.compactMap { $0.url?.absoluteString }).count == 2)
    let imageLink = try #require(links.first { $0.url?.host() == "example.com" })
    // PDF space starts at the bottom left: the page is 842 points high.
    let height = document.pages[0].size.height
    #expect(abs(imageLink.bounds.minY - (height - 60)) < 1)
    #expect(abs(imageLink.bounds.minX - 10) < 1)
  }
}
