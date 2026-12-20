import Foundation
import Testing

@testable import KakimoKit

/// Not on the main actor on purpose: these tests only compile if reading and writing a package
/// need no actor, which is what lets AppKit do both on its own queues.
struct DocumentContentsTests {
  private func makeContents() -> DocumentContents {
    let stroke = Stroke(
      points: (0..<30).map { index in
        StrokePoint(
          x: Double(index) * 3, y: 100 + Double(index), pressure: 0.5, tiltX: 0.1, tiltY: -0.2,
          time: Double(index) * 0.008)
      })
    let hidden = Layer(name: "Hidden", isVisible: false, strokes: [stroke])
    return DocumentContents(
      pages: [
        .init(
          background: PageBackground(style: .grid, paperColor: [1, 0.98, 0.9, 1]),
          layers: [Layer(name: "Ink", strokes: [stroke, Stroke()]), hidden],
          activeLayerID: hidden.id),
        .init(size: PageSize(width: 612, height: 792), background: PageBackground(style: .dots)),
      ],
      attachments: ["background.pdf": Data("%PDF-1.7".utf8)])
  }

  @Test func roundTripsThroughAPackageOffTheMainActor() throws {
    let original = makeContents()
    #expect(try DocumentContents(fileWrapper: original.fileWrapper()) == original)
  }

  @Test func roundTripsThroughAPackageOnDisk() throws {
    let original = makeContents()
    let url = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString).appendingPathExtension(DocumentFormat.fileExtension)
    defer { try? FileManager.default.removeItem(at: url) }
    try original.fileWrapper().write(to: url, options: .atomic, originalContentsURL: nil)
    #expect(
      try DocumentContents(fileWrapper: FileWrapper(url: url, options: .immediate)) == original)
  }

  @Test func readsConcurrently() async throws {
    let original = makeContents()
    // A wrapper built in memory is only read here, never changed, so sharing it is safe.
    nonisolated(unsafe) let shared = try original.fileWrapper()
    let results = try await withThrowingTaskGroup(of: DocumentContents.self) { group in
      for _ in 0..<8 { group.addTask { try DocumentContents(fileWrapper: shared) } }
      return try await group.reduce(into: []) { $0.append($1) }
    }
    #expect(results.count == 8)
    #expect(results.allSatisfy { $0 == original })
  }

  @Test @MainActor func buildsTheSameDocumentItWasTakenFrom() throws {
    let contents = makeContents()
    let document = Document(contents: contents)
    #expect(DocumentContents(document) == contents)
    #expect(document.pages[0].activeLayerID == contents.pages[0].activeLayerID)
    #expect(document.attachments == contents.attachments)
  }

  @Test func normalizesPagesLikeThePageModel() {
    let page = DocumentContents.PageContents(layers: [], activeLayerID: UUID())
    #expect(page.layers.count == 1)
    #expect(page.activeLayerID == page.layers[0].id)
    #expect(DocumentContents().pages.count == 1)
  }
}
