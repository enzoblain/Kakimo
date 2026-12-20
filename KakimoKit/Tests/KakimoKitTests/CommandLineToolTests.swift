import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers

@testable import KakimoKit

@MainActor
struct CommandLineToolTests {
  /// What one run of the tool printed and returned.
  private struct Run {
    var status: CommandLineTool.ExitStatus
    var output = ""
    var error = ""
  }

  private func run(_ arguments: [String]) -> Run {
    var output = ""
    var error = ""
    let status = CommandLineTool.run(
      arguments, standardOutput: { output += $0 }, standardError: { error += $0 })
    return Run(status: status, output: output, error: error)
  }

  private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private func save(_ document: Document, in folder: URL) throws -> URL {
    let url = folder.appendingPathComponent("doc.kakimo")
    try DocumentContents(document).fileWrapper().write(
      to: url, options: .atomic, originalContentsURL: nil)
    return url
  }

  /// A package whose `document.json` holds the given text.
  private func savePackage(json: String, in folder: URL) throws -> URL {
    let url = folder.appendingPathComponent("broken.kakimo")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try Data(json.utf8).write(to: url.appendingPathComponent("document.json"))
    return url
  }

  /// A one-page PDF carrying the text "Hello Kakimo".
  private func textPDF() throws -> Data {
    let data = NSMutableData()
    let consumer = try #require(CGDataConsumer(data: data))
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    context.beginPDFPage(nil)
    context.textPosition = CGPoint(x: 72, y: 700)
    CTLineDraw(
      CTLineCreateWithAttributedString(NSAttributedString(string: "Hello Kakimo")), context)
    context.endPDFPage()
    context.closePDF()
    return data as Data
  }

  /// A solid blue PNG.
  private func png() throws -> Data {
    let context = try #require(
      CGContext(
        data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
  }

  private func line(y: Double, pen: Pen = .standard) -> Stroke {
    Stroke(
      points: (0..<20).map { StrokePoint(x: 100 + Double($0) * 10, y: y, time: Double($0) / 100) },
      pen: pen)
  }

  /// A PDF-backed page and a paper page holding every kind of object, and a hidden layer.
  private func documentWithEveryObject() async throws -> Document {
    let document = try Document(pdf: try textPDF())
    let pdfPage = document.pages[0]
    pdfPage.add(Highlight(rects: [CGRect(x: 70, y: 80, width: 100, height: 20)]))
    pdfPage.add(line(y: 200))

    let page = document.addPage()
    page.add(line(y: 100, pen: Pen(color: [1, 0, 0, 1], width: 4, dash: .dashed)))
    page.add(line(y: 130, pen: .highlighter))
    page.add(line(y: 160, pen: .whiteout))
    let start = StrokePoint(x: 100, y: 200)
    let end = StrokePoint(x: 300, y: 300)
    page.add(try #require(ShapeBuilder.stroke(.rectangle, from: start, to: end)))
    page.add(try #require(ShapeBuilder.stroke(.ellipse, from: start, to: end)))
    page.add(
      TextBox(text: "Typed note", x: 100, y: 350, link: "https://example.com/kakimo"))
    try #require(document.insertImage(data: try png(), on: page) != nil)
    let rendering = try await LaTeXRenderer(engine: nil).render(
      "x^2", fontSize: 18, color: [0, 0, 0, 1])
    document.insertFormula(
      rendering, source: "x^2", packages: [], color: [0, 0, 0, 1], fontSize: 18, on: page,
      centeredAt: CGPoint(x: 300, y: 600))
    let hidden = page.addLayer(named: "Hidden")
    page.add(line(y: 700))
    #expect(page.setLayerVisible(false, for: hidden.id))
    return document
  }

  /// The pixels of a PDF page drawn at its own size, to compare two exports.
  private func pixels(of page: PDFPage) throws -> Data {
    let image = page.thumbnail(of: page.bounds(for: .mediaBox).size, for: .mediaBox)
    let cg = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    return try #require(cg.dataProvider?.data as Data?)
  }

  @Test func exportsEveryObjectKindAsTheAppDoes() async throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let document = try await documentWithEveryObject()
    let source = try save(document, in: folder)
    let output = folder.appendingPathComponent("out.pdf")

    let result = run(["export", source.path, "--pdf", output.path])

    #expect(result.status == .success)
    #expect(result.error.isEmpty)
    let pdf = try #require(PDFDocument(url: output))
    #expect(pdf.pageCount == 2)
    #expect(pdf.string?.contains("Hello Kakimo") == true)
    #expect(pdf.string?.contains("Typed note") == true)
    let links = try #require(pdf.page(at: 1)).annotations.compactMap(\.url)
    #expect(links == [URL(string: "https://example.com/kakimo")])

    // The app's File > Export as PDF goes through the same exporter: the pages must match.
    let appData = try #require(PDFExporter.export(document))
    let app = try #require(PDFDocument(data: appData))
    #expect(app.pageCount == pdf.pageCount)
    for index in 0..<pdf.pageCount {
      let tool = try #require(pdf.page(at: index))
      let expected = try #require(app.page(at: index))
      #expect(tool.bounds(for: .mediaBox) == expected.bounds(for: .mediaBox))
      #expect(try pixels(of: tool) == pixels(of: expected))
    }
  }

  @Test func leavesOutHiddenLayers() async throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let document = Document()
    document.pages[0].add(line(y: 100))
    let shown = folder.appendingPathComponent("shown.pdf")
    #expect(
      run(["export", try save(document, in: folder).path, "--pdf", shown.path]).status == .success)
    let page = document.pages[0]
    #expect(page.setLayerVisible(false, for: page.activeLayerID))
    let hidden = folder.appendingPathComponent("hidden.pdf")
    #expect(
      run(["export", try save(document, in: folder).path, "--pdf", hidden.path]).status == .success)
    let blank = folder.appendingPathComponent("blank.pdf")
    #expect(
      run(["export", try save(Document(), in: folder).path, "--pdf", blank.path]).status == .success
    )

    // Each PDFDocument is kept alive while its page is drawn: PDFKit does not support drawing
    // a page whose document is gone.
    let shownPDF = try #require(PDFDocument(url: shown))
    let hiddenPDF = try #require(PDFDocument(url: hidden))
    let blankPDF = try #require(PDFDocument(url: blank))
    let shownPixels = try pixels(of: try #require(shownPDF.page(at: 0)))
    let hiddenPixels = try pixels(of: try #require(hiddenPDF.page(at: 0)))
    let blankPixels = try pixels(of: try #require(blankPDF.page(at: 0)))
    #expect(hiddenPixels != shownPixels)
    #expect(hiddenPixels == blankPixels)
  }

  @Test func refusesACorruptedDocument() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = try savePackage(json: #"{"format":"kakimo","version":6,"pages":7}"#, in: folder)
    let output = folder.appendingPathComponent("out.pdf")

    let result = run(["export", source.path, "--pdf", output.path])

    #expect(result.status == .failure)
    #expect(result.status.rawValue != 0)
    #expect(result.error.contains("cannot be opened: it is damaged"))
    #expect(!FileManager.default.fileExists(atPath: output.path))
  }

  @Test func refusesAFileThatIsNotADocument() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = try savePackage(json: "not json", in: folder)
    let result = run(["export", source.path, "--pdf", folder.appendingPathComponent("o.pdf").path])
    #expect(result.status == .failure)
    #expect(result.error.contains("it is not a Kakimo document"))
  }

  @Test func refusesALaterFormatVersion() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let later = DocumentFormat.currentVersion + 1
    let source = try savePackage(json: #"{"format":"kakimo","version":\#(later)}"#, in: folder)
    let result = run(["export", source.path, "--pdf", folder.appendingPathComponent("o.pdf").path])
    #expect(result.status == .failure)
    #expect(result.error.contains("later version of Kakimo"))
  }

  @Test func refusesADocumentThatDoesNotExist() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let missing = folder.appendingPathComponent("missing.kakimo").path
    let result = run(["export", missing, "--pdf", folder.appendingPathComponent("o.pdf").path])
    #expect(result.status == .failure)
    #expect(result.error.contains("cannot be read"))
  }

  @Test func reportsAnOutputThatCannotBeWritten() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = try save(Document(), in: folder)
    let output = folder.appendingPathComponent("no-such-folder/out.pdf").path
    let result = run(["export", source.path, "--pdf", output])
    #expect(result.status == .failure)
    #expect(result.error.contains("cannot be written"))
  }

  @Test func exportsImagesOfARangeAtAResolution() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let document = Document()
    document.addPage()
    document.addPage()
    let input = try save(document, in: folder)
    let out = folder.appendingPathComponent("images")
    let result = run([
      "export", input.path, "--png", out.path, "--svg", out.path, "--range", "2-3",
      "--png-dpi", "72", "--no-ruling",
    ])
    #expect(result.status == .success)
    let names = try FileManager.default.contentsOfDirectory(atPath: out.path).sorted()
    #expect(names == ["Page 2.png", "Page 2.svg", "Page 3.png", "Page 3.svg"])
    let source = try #require(
      CGImageSourceCreateWithURL(out.appendingPathComponent("Page 2.png") as CFURL, nil))
    #expect(
      try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)).width
        == Int(document.pages[0].size.width.rounded(.up)))
  }

  @Test func rejectsAPageRangeOutsideTheDocument() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let input = try save(Document(), in: folder)
    let result = run([
      "export", input.path, "--pdf", folder.appendingPathComponent("o.pdf").path, "--range", "3",
    ])
    #expect(result.status == .failure)
    #expect(result.error.contains("page range"))
  }

  @Test(arguments: [
    [],
    ["print"],
    ["export"],
    ["export", "doc.kakimo"],
    ["export", "--pdf", "out.pdf"],
    ["export", "doc.kakimo", "--pdf"],
    ["export", "doc.kakimo", "--png"],
    ["export", "doc.kakimo", "--range", "1-2"],
    ["export", "doc.kakimo", "--pdf", "a.pdf", "--png-dpi", "0"],
    ["export", "doc.kakimo", "--pdf", "a.pdf", "--frobnicate"],
    ["export", "a.kakimo", "b.kakimo", "--pdf", "out.pdf"],
    ["export", "doc.kakimo", "--pdf", "a.pdf", "--pdf", "b.pdf"],
  ])
  func reportsAUsageError(arguments: [String]) {
    let result = run(arguments)
    #expect(result.status == .usage)
    #expect(result.status.rawValue == 2)
    #expect(result.output.isEmpty)
    #expect(result.error.contains("Usage: kakimo export"))
  }

  @Test(arguments: [["--help"], ["-h"], ["export", "--help"]])
  func printsTheHelp(arguments: [String]) {
    let result = run(arguments)
    #expect(result.status == .success)
    #expect(result.output.contains("Usage: kakimo export <document.kakimo> [--pdf <file.pdf>]"))
    #expect(result.error.isEmpty)
  }
}
