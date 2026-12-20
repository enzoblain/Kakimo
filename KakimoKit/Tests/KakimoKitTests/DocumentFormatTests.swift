import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct DocumentFormatTests {
  /// A document with every element the format holds: several pages of different sizes and
  /// backgrounds (every pattern, colored paper and lines, custom spacing), several layers with
  /// names, visibility and an active layer that is not the top one, strokes with pressure, tilt
  /// and time, strokes of every pen kind and dash with colors, opacity, fill and polylines, an
  /// empty layer, an empty stroke, a page on an attached PDF with highlights, and attachments.
  private func makeFullDocument() -> Document {
    var generator = SystemRandomNumberGenerator()
    func randomStroke(count: Int, pen: Pen = .standard, isPolyline: Bool = false) -> Stroke {
      Stroke(
        points: (0..<count).map { index in
          StrokePoint(
            x: Double.random(in: 0...595, using: &generator),
            y: Double.random(in: 0...842, using: &generator),
            pressure: Double.random(in: 0...1, using: &generator),
            tiltX: Double.random(in: -1...1, using: &generator),
            tiltY: Double.random(in: -1...1, using: &generator),
            time: Double(index) * 0.008 + Double.random(in: 0..<0.004, using: &generator))
        }, pen: pen, isPolyline: isPolyline)
    }
    let styled = Pen.Dash.allCases.map { dash in
      randomStroke(
        count: 8,
        pen: Pen(
          color: [0.1, 0.5, 0.9, 0.4], width: 3.25, minimumPressureWidth: 0.6, dash: dash,
          fill: 0.3),
        isPolyline: dash == .dashed)
    }
    let tools = [
      randomStroke(count: 5, pen: .highlighter), randomStroke(count: 5, pen: .whiteout),
    ]
    let background = Layer(name: "Background", strokes: [randomStroke(count: 120)])
    let hidden = Layer(
      name: "Notes — brouillon ✏️ \"quoted\"", isVisible: false,
      strokes: [randomStroke(count: 2), randomStroke(count: 1)])
    let empty = Layer(name: "Empty")
    let first = Page(
      size: .a4,
      background: PageBackground(
        style: .ruledWithMargin, paperColor: [1, 0.98, 0.9, 1], lineColor: [0.2, 0.4, 0.6, 0.5],
        spacing: 21.5),
      layers: [background, hidden, empty], activeLayerID: hidden.id)
    let second = Page(
      size: PageSize(width: 612, height: 792), background: PageBackground(style: .grid),
      layers: [Layer(strokes: [randomStroke(count: 40), Stroke()] + styled + tools)])
    let third = Page(size: PageSize(widthInMillimetres: 148, heightInMillimetres: 210))
    // One more page per remaining pattern, so every style is written and read back.
    let others = [PageBackground.Style.ruled, .dots, .isometric].map { style in
      Page(
        background: PageBackground(
          style: style, paperColor: [0.9, 0.95, 1, 1], lineColor: [0, 0, 0, 1], spacing: 12))
    }
    let annotated = Page(
      size: PageSize(width: 612, height: 792),
      layers: [Layer(strokes: [randomStroke(count: 6, pen: .highlighter, isPolyline: true)])],
      pdf: PDFPageReference(attachment: "background.pdf", index: 2),
      highlights: [
        Highlight(
          rects: [
            CGRect(x: 72, y: 100, width: 240, height: 14),
            CGRect(x: 72, y: 116, width: 180.5, height: 14),
          ], color: [1, 0.9, 0.2, 0.4]),
        Highlight(rects: [CGRect(x: 300, y: 400, width: 50, height: 12)]),
      ])
    return Document(
      pages: [first, second, third, annotated] + others,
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
      #expect(page.background == expected.background)
      #expect(page.layers == expected.layers)
      #expect(page.activeLayerID == expected.activeLayerID)
      #expect(page.pdf == expected.pdf)
      #expect(page.highlights == expected.highlights)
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
      Page(
        size: PageSize(width: 612, height: 792),
        background: PageBackground(style: .ruled, lineColor: [0, 0, 0, 1], spacing: 20),
        layers: [layer])
    ])
    let data = try #require(
      try document.fileWrapper().fileWrappers?["document.json"]?.regularFileContents)
    #expect(
      String(decoding: data, as: UTF8.self)
        == """
        {"format":"kakimo","pages":[{"activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",\
        "background":{"lineColor":[0,0,0,1],"paperColor":[1,1,1,1],"spacing":20,\
        "style":"ruled"},"height":792,"layers":[{"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",\
        "name":"Ink","strokes":[{"pen":{"color":[0,0,0,1],"dash":"solid","fill":0,"kind":"pen",\
        "minimumPressureWidth":0.25,"width":1.41},\
        "points":[10,20,0.5,-0.25,0.75,0,30.5,40,1,0,0,0.125],"polyline":false}],\
        "visible":true}],"width":612}],"version":7}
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
        {"format":"kakimo","version":2,"future":true,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","pageNumber":true,"background":\
        {"style":"dots","paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10,"angle":3},\
        "layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[]}]}]}
        """,
      attachments: [
        ".DS_Store": FileWrapper(regularFileWithContents: Data([1])),
        "a.png": FileWrapper(regularFileWithContents: Data([2])),
      ])
    let document = try Document(fileWrapper: wrapper)
    #expect(document.pages[0].size == PageSize(width: 100, height: 50))
    #expect(document.pages[0].background.style == .dots)
    #expect(document.attachments == ["a.png": Data([2])])
  }

  @Test func version1PageOpensOnPlainPaperAndSavesAsTheCurrentVersion() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":1,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[\
        {"points":[1,2,0.5,0,0,0]}]}]}]}
        """)
    let document = try Document(fileWrapper: wrapper)
    #expect(document.pages[0].background == .plain)
    #expect(document.pages[0].strokes.count == 1)
    #expect(try json(document)["version"] as? Int == DocumentFormat.currentVersion)
  }

  @Test func outOfRangeBackgroundValuesAreClamped() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":2,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":{"style":"grid",\
        "paperColor":[2,-1,0.5,1],"lineColor":[0,0,0,1],"spacing":0},"layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[]}]}]}
        """)
    let background = try Document(fileWrapper: wrapper).pages[0].background
    #expect(background.paperColor == [1, 0, 0.5, 1])
    #expect(background.spacing == 2)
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

  @Test func version2StrokeOpensWithTheStandardPenAndSavesItsStyle() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":2,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":{"style":"plain",\
        "paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10},"layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[\
        {"points":[1,2,0.5,0,0,0,3,4,0.5,0,0,0.1]}]}]}]}
        """)
    let document = try Document(fileWrapper: wrapper)
    let stroke = try #require(document.pages[0].strokes.first)
    #expect(stroke.pen == .standard)
    #expect(!stroke.isPolyline)
    let saved = try json(document)
    #expect(saved["version"] as? Int == DocumentFormat.currentVersion)
    let pages = try #require(saved["pages"] as? [[String: Any]])
    let layers = try #require(pages.first?["layers"] as? [[String: Any]])
    let strokes = try #require(layers.first?["strokes"] as? [[String: Any]])
    #expect(strokes.first?["pen"] != nil)
    #expect(strokes.first?["polyline"] as? Bool == false)
  }

  @Test func version3PdfPageOpensWithStandardPenStrokes() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":3,"pages":[{"width":612,"height":792,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":{"style":"plain",\
        "paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10},\
        "pdf":{"attachment":"lecture.pdf","page":1},"layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[\
        {"points":[1,2,0.5,0,0,0,3,4,0.5,0,0,0.1]}]}]}]}
        """,
      attachments: ["lecture.pdf": FileWrapper(regularFileWithContents: Data("%PDF".utf8))])
    let document = try Document(fileWrapper: wrapper)
    let page = document.pages[0]
    #expect(page.pdf == PDFPageReference(attachment: "lecture.pdf", index: 1))
    #expect(page.highlights.isEmpty)
    let stroke = try #require(page.strokes.first)
    #expect(stroke.pen == .standard)
    #expect(!stroke.isPolyline)
    #expect(try json(document)["version"] as? Int == DocumentFormat.currentVersion)
  }

  @Test func version4HighlightsOpenWithStandardPenStrokes() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":4,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":{"style":"plain",\
        "paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10},\
        "highlights":[{"id":"0C2E8B5A-3F1D-4A7C-9E6B-5D4A3C2B1A09","rects":[[1,2,30,4]],\
        "color":[1,0.9,0.2,0.4]}],"layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[\
        {"points":[1,2,0.5,0,0,0,3,4,0.5,0,0,0.1]}]}]}]}
        """)
    let document = try Document(fileWrapper: wrapper)
    let page = document.pages[0]
    #expect(page.pdf == nil)
    #expect(
      page.highlights == [
        Highlight(
          id: try #require(UUID(uuidString: "0C2E8B5A-3F1D-4A7C-9E6B-5D4A3C2B1A09")),
          rects: [CGRect(x: 1, y: 2, width: 30, height: 4)], color: [1, 0.9, 0.2, 0.4])
      ])
    let stroke = try #require(page.strokes.first)
    #expect(stroke.pen == .standard)
    #expect(!stroke.isPolyline)
    let saved = try json(document)
    #expect(saved["version"] as? Int == DocumentFormat.currentVersion)
    let pages = try #require(saved["pages"] as? [[String: Any]])
    #expect((pages.first?["highlights"] as? [Any])?.count == 1)
  }

  @Test func everyPenStyleRoundTrips() throws {
    let pens =
      Pen.Dash.allCases.map { Pen(color: [0.2, 0.3, 0.4, 0.5], width: 7, dash: $0, fill: 0.75) }
      + [.standard, .highlighter, .whiteout]
    let strokes = pens.enumerated().map { index, pen in
      Stroke(
        points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 10, y: Double(index), time: 0.1)],
        pen: pen, isPolyline: index.isMultiple(of: 2))
    }
    let original = Document(pages: [Page(strokes: strokes)])
    let loaded = try Document(fileWrapper: try original.fileWrapper())
    #expect(loaded.pages[0].strokes == strokes)
  }

  @Test func outOfRangePenValuesAreClamped() throws {
    let wrapper = package(
      json: """
        {"format":"kakimo","version":5,"pages":[{"width":100,"height":50,\
        "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":{"style":"plain",\
        "paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10},"layers":[\
        {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,"strokes":[\
        {"points":[],"polyline":true,"pen":{"kind":"highlighter","color":[2,-1,0.5,1.5],\
        "width":-3,"minimumPressureWidth":4,"dash":"dotted","fill":-1}}]}]}]}
        """)
    let stroke = try #require(try Document(fileWrapper: wrapper).pages[0].strokes.first)
    #expect(stroke.pen.kind == .highlighter)
    #expect(stroke.pen.color == [1, 0, 0.5, 1])
    #expect(stroke.pen.width == 0)
    #expect(stroke.pen.minimumPressureWidth == 1)
    #expect(stroke.pen.dash == .dotted)
    #expect(stroke.pen.fill == 0)
    #expect(stroke.isPolyline)
  }

  // MARK: Errors

  @Test func refusesALaterVersion() {
    expectError(
      .unsupportedVersion(8),
      opening: package(json: #"{"format":"kakimo","version":8,"pages":"anything"}"#))
  }

  @Test func refusesBrokenStrokeStyles() {
    func document(stroke: String) -> FileWrapper {
      package(
        json: """
          {"format":"kakimo","version":5,"pages":[{"width":100,"height":50,\
          "activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","background":{"style":"plain",\
          "paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10},"layers":[\
          {"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true,\
          "strokes":[\(stroke)]}]}]}
          """)
    }
    let pen =
      #"{"kind":"pen","color":[0,0,0,1],"width":1,"minimumPressureWidth":0.25,"dash":"solid","fill":0}"#
    expectCorrupted(opening: document(stroke: #"{"points":[],"polyline":false}"#))
    expectCorrupted(opening: document(stroke: #"{"points":[],"pen":\#(pen)}"#))
    let brokenPens = [
      pen.replacingOccurrences(of: "solid", with: "wavy"),
      pen.replacingOccurrences(of: #""pen""#, with: #""brush""#),
      pen.replacingOccurrences(of: "[0,0,0,1]", with: "[0,0,0]"),
    ]
    for broken in brokenPens {
      expectCorrupted(
        opening: document(stroke: #"{"points":[],"polyline":false,"pen":\#(broken)}"#))
    }
  }

  @Test func refusesWhatIsNotAKakimoDocument() {
    expectError(.notADocument, opening: FileWrapper(regularFileWithContents: Data("{}".utf8)))
    expectError(.notADocument, opening: FileWrapper(directoryWithFileWrappers: [:]))
    expectError(.notADocument, opening: package(json: "not json"))
    expectError(.notADocument, opening: package(json: #"{"format":"other","version":1}"#))
  }

  @Test func refusesBrokenContents() {
    let layer = #"{"id":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","name":"A","visible":true"#
    let plain = #"{"style":"plain","paperColor":[1,1,1,1],"lineColor":[0,0,0,1],"spacing":10}"#
    func document(_ pages: String) -> FileWrapper {
      package(json: #"{"format":"kakimo","version":2,"pages":\#(pages)}"#)
    }
    func page(width: String = "100", background: String? = plain, layers: String) -> String {
      let key = background.map { #""background":\#($0),"# } ?? ""
      return
        #"[{"width":\#(width),"height":50,\#(key)"activeLayer":"6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40","layers":\#(layers)}]"#
    }
    let validLayers = "[\(layer),\"strokes\":[]}]"
    expectCorrupted(opening: document(page(background: nil, layers: validLayers)))
    expectCorrupted(
      opening: document(
        page(
          background: plain.replacingOccurrences(of: "plain", with: "wavy"),
          layers: validLayers)))
    expectCorrupted(
      opening: document(
        page(
          background: plain.replacingOccurrences(of: "[1,1,1,1]", with: "[1,1,1]"),
          layers: validLayers)))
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
            #"{"format":"kakimo","version":2,"pages":\#(page(layers: validLayers))}"#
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
