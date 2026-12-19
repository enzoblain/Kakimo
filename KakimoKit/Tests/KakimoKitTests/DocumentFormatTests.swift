import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct DocumentFormatTests {
  /// A document with every element the format holds: several pages of different sizes,
  /// several layers with names, visibility and an active layer that is not the top one,
  /// strokes with pressure, tilt and time, an empty layer, an empty stroke and attachments.
  private func makeFullDocument() -> Document {
    var generator = SystemRandomNumberGenerator()
    func randomStroke(count: Int) -> Stroke {
      Stroke(
        points: (0..<count).map { index in
          StrokePoint(
            x: Double.random(in: 0...595, using: &generator),
            y: Double.random(in: 0...842, using: &generator),
            pressure: Double.random(in: 0...1, using: &generator),
            tiltX: Double.random(in: -1...1, using: &generator),
            tiltY: Double.random(in: -1...1, using: &generator),
            time: Double(index) * 0.008 + Double.random(in: 0..<0.004, using: &generator))
        })
    }
    let background = Layer(name: "Background", strokes: [randomStroke(count: 120)])
    let hidden = Layer(
      name: "Notes — brouillon ✏️ \"quoted\"", isVisible: false,
      strokes: [randomStroke(count: 2), randomStroke(count: 1)])
    let empty = Layer(name: "Empty")
    let first = Page(
      size: .a4, layers: [background, hidden, empty], activeLayerID: hidden.id)
    let second = Page(
      size: PageSize(width: 612, height: 792),
      layers: [Layer(strokes: [randomStroke(count: 40), Stroke()])])
    let third = Page(size: PageSize(widthInMillimetres: 148, heightInMillimetres: 210))
    return Document(
      pages: [first, second, third],
      attachments: [
        "background.pdf": Data("%PDF-1.7 not really".utf8),
        "image 1.png": Data((0..<256).map { UInt8($0) }),
        "empty.bin": Data(),
      ])
  }

  /// Checks that two documents hold the same content.
  private func expectSameContent(_ loaded: Document, _ original: Document) {
    #expect(loaded.pages.count == original.pages.count)
    for (page, expected) in zip(loaded.pages, original.pages) {
      #expect(page.size == expected.size)
      #expect(page.layers == expected.layers)
      #expect(page.activeLayerID == expected.activeLayerID)
    }
    #expect(loaded.attachments == original.attachments)
  }

  private func temporaryURL() -> URL {
    FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString)
      .appendingPathExtension(DocumentFormat.fileExtension)
  }

  private func json(_ document: Document) throws -> [String: Any] {
    let wrapper = try document.fileWrapper()
    let data = try #require(wrapper.fileWrappers?["document.json"]?.regularFileContents)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  private func package(json: String, attachments: [String: FileWrapper]? = nil) -> FileWrapper {
    var children = ["document.json": FileWrapper(regularFileWithContents: Data(json.utf8))]
    if let attachments {
      children["attachments"] = FileWrapper(directoryWithFileWrappers: attachments)
    }
    return FileWrapper(directoryWithFileWrappers: children)
  }

  private func expectError(_ expected: DocumentFormatError, opening wrapper: FileWrapper) {
    #expect(throws: expected) { try Document(fileWrapper: wrapper) }
  }

  private func expectCorrupted(opening wrapper: FileWrapper) {
    #expect {
      try Document(fileWrapper: wrapper)
    } throws: { error in
      guard case .corrupted = error as? DocumentFormatError else { return false }
      return true
    }
  }

  // MARK: Round trip

  @Test func fullDocumentRoundTripsInMemory() throws {
    let original = makeFullDocument()
    let loaded = try Document(fileWrapper: try original.fileWrapper())
    expectSameContent(loaded, original)
  }

  @Test func fullDocumentRoundTripsOnDisk() throws {
    let original = makeFullDocument()
    let url = temporaryURL()
    defer { try? FileManager.default.removeItem(at: url) }
    try original.fileWrapper().write(to: url, options: .atomic, originalContentsURL: nil)

    let loaded = try Document(fileWrapper: try FileWrapper(url: url, options: .immediate))
    expectSameContent(loaded, original)
    #expect(
      FileManager.default.fileExists(atPath: url.appending(path: "attachments/image 1.png").path))
  }

  @Test func defaultDocumentRoundTripsWithoutAttachmentsFolder() throws {
    let original = Document()
    let wrapper = try original.fileWrapper()
    #expect(wrapper.fileWrappers?["attachments"] == nil)
    expectSameContent(try Document(fileWrapper: wrapper), original)
  }

  @Test func savingTwiceGivesTheSameBytes() throws {
    let document = makeFullDocument()
    let first = try document.fileWrapper().fileWrappers?["document.json"]?.regularFileContents
    let second = try document.fileWrapper().fileWrappers?["document.json"]?.regularFileContents
    #expect(first == second)
  }

  @Test func savingAgainAfterLoadingGivesTheSameBytes() throws {
    let document = makeFullDocument()
    let saved = try document.fileWrapper()
    let resaved = try Document(fileWrapper: saved).fileWrapper()
    #expect(
      saved.fileWrappers?["document.json"]?.regularFileContents
        == resaved.fileWrappers?["document.json"]?.regularFileContents)
  }

  @Test func loadedDocumentUsesTheGivenUndoManager() throws {
    let manager = UndoManager()
    let loaded = try Document(fileWrapper: makeFullDocument().fileWrapper(), undoManager: manager)
    #expect(loaded.undoManager === manager)
    #expect(loaded.pages.allSatisfy { $0.undoManager === manager })
  }

  // MARK: Spec

  @Test func jsonMatchesTheSpec() throws {
    let layer = Layer(
      id: try #require(UUID(uuidString: "6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40")), name: "Ink",
      strokes: [
        Stroke(points: [
          StrokePoint(x: 10, y: 20, pressure: 0.5, tiltX: -0.25, tiltY: 0.75, time: 0),
          StrokePoint(x: 30.5, y: 40, pressure: 1, time: 0.125),
        ])
      ])
    let document = Document(pages: [
      Page(size: PageSize(width: 612, height: 792), layers: [layer])
    ])
    let data = try #require(
      try document.fileWrapper().fileWrappers?["document.json"]?.regularFileContents)
    #expect(
      String(decoding: data, as: UTF8.self)
        == """
        {"format":"kakimo","pages":[{"activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",\
        "height":792,"layers":[{"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"Ink",\
        "strokes":[{"points":[10,20,0.5,-0.25,0.75,0,30.5,40,1,0,0,0.125]}],"visible":true}],\
        "width":612}],"version":1}
        """)
  }

  @Test func writesTheCurrentVersion() throws {
    let object = try json(Document())
    #expect(object["format"] as? String == "kakimo")
    #expect(object["version"] as? Int == DocumentFormat.currentVersion)
  }

  @Test func ignoresUnknownKeysAndHiddenAttachments() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":1,"future":true,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":"dots","layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[]}]}]}
        """,
      attachments: [
        ".DS_Store": FileWrapper(regularFileWithContents: Data([1])),
        "a.png": FileWrapper(regularFileWithContents: Data([2])),
      ])
    let document = try Document(fileWrapper: wrapper)
    #expect(document.pages[0].size == PageSize(width: 100, height: 50))
    #expect(document.attachments == ["a.png": Data([2])])
  }

  @Test func unknownActiveLayerFallsBackToTheTopLayer() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":1,"pages":[{"width":100,"height":50,\
        "activeLayer":"00000000-0000-0000-0000-000000000000","layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[]},\
        {"id":"7F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"B","visible":true,"strokes":[]}]}]}
        """)
    let page = try Document(fileWrapper: wrapper).pages[0]
    #expect(page.activeLayer.name == "B")
  }

  // MARK: Errors

  @Test func refusesALaterVersion() {
    expectError(
      .unsupportedVersion(2),
      opening: package(json: #"{"format":"kakimo","version":2,"pages":"anything"}"#))
  }

  @Test func refusesWhatIsNotAKakimoDocument() {
    expectError(.notADocument, opening: FileWrapper(regularFileWithContents: Data("{}".utf8)))
    expectError(.notADocument, opening: FileWrapper(directoryWithFileWrappers: [:]))
    expectError(.notADocument, opening: package(json: "not json"))
    expectError(.notADocument, opening: package(json: #"{"format":"other","version":1}"#))
  }

  @Test func refusesBrokenContents() {
    let layer = #"{"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true"#
    func document(_ pages: String) -> FileWrapper {
      package(json: #"{"format":"kakimo","version":1,"pages":\#(pages)}"#)
    }
    func page(width: String = "100", layers: String) -> String {
      #"[{"width":\#(width),"height":50,"activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","layers":\#(layers)}]"#
    }
    expectCorrupted(opening: document("[]"))
    expectCorrupted(opening: document(#"[{"width":100}]"#))
    expectCorrupted(opening: document(page(layers: "[]")))
    expectCorrupted(opening: document(page(width: "0", layers: "[\(layer),\"strokes\":[]}]")))
    expectCorrupted(
      opening: document(page(layers: "[\(layer),\"strokes\":[]},\(layer),\"strokes\":[]}]")))
    expectCorrupted(
      opening: document(page(layers: "[\(layer),\"strokes\":[{\"points\":[1,2,3]}]}]")))
    expectCorrupted(opening: package(json: #"{"format":"kakimo","version":0,"pages":[]}"#))
    expectCorrupted(
      opening: FileWrapper(directoryWithFileWrappers: [
        "document.json": FileWrapper(
          regularFileWithContents: Data(
            #"{"format":"kakimo","version":1,"pages":\#(page(layers: "[\(layer),\"strokes\":[]}]"))}"#
              .utf8)),
        "attachments": FileWrapper(regularFileWithContents: Data()),
      ]))
  }

  @Test func refusesToSaveAnInvalidAttachmentName() {
    for name in ["", ".hidden", "a/b", "a:b", "a\0b"] {
      let document = Document(attachments: [name: Data()])
      #expect(throws: DocumentFormatError.invalidAttachmentName(name)) {
        try document.fileWrapper()
      }
    }
  }

  @Test func refusesToSaveANonFiniteCoordinate() {
    let document = Document(pages: [
      Page(strokes: [Stroke(points: [StrokePoint(x: .infinity, y: 0)])])
    ])
    #expect(throws: DocumentFormatError.unencodableValue) { try document.fileWrapper() }
  }
}
