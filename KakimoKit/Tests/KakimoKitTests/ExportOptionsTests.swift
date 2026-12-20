import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing

@testable import KakimoKit

@MainActor
struct ExportOptionsTests {
  private func stroke(y: Double = 100) -> Stroke {
    Stroke(
      points: (0..<20).map { StrokePoint(x: 100 + Double($0) * 10, y: y, time: Double($0) / 100) }
    )
  }

  private func documentOfThreePages() -> Document {
    let document = Document()
    document.addPage()
    document.addPage()
    return document
  }

  // MARK: Page ranges

  @Test func parsesRanges() {
    #expect(ExportOptions.parsePageRange("1-3,5", count: 6) == [0, 1, 2, 4])
    #expect(ExportOptions.parsePageRange("4-", count: 6) == [3, 4, 5])
    #expect(ExportOptions.parsePageRange(" 2 , 2 ", count: 6) == [1])
    #expect(ExportOptions.parsePageRange("", count: 3) == [0, 1, 2])
  }

  @Test(arguments: ["0", "7", "3-1", "a", "1,,2", "1-2-3", "-"])
  func rejectsBadRanges(text: String) {
    #expect(ExportOptions.parsePageRange(text, count: 6) == nil)
  }

  @Test func pageIndicesDropWhatIsOutsideTheDocument() {
    #expect(ExportOptions(pages: [5, 1, 1, -1, 0]).pageIndices(count: 3) == [0, 1])
    #expect(ExportOptions().pageIndices(count: 2) == [0, 1])
  }

  @Test func dpiIsClamped() {
    #expect(ExportOptions(dpi: 0).dpi == 1)
    #expect(ExportOptions(dpi: 99_999).dpi == 2400)
    #expect(ExportOptions(dpi: 72).scale == 1)
  }

  // MARK: PDF

  @Test func pdfKeepsOnlyTheSelectedPages() throws {
    let data = try #require(
      PDFExporter.export(documentOfThreePages(), options: ExportOptions(pages: [0, 2])))
    #expect(PDFDocument(data: data)?.pageCount == 2)
  }

  @Test func pdfWithNoSelectedPageIsNil() {
    #expect(PDFExporter.export(Document(), options: ExportOptions(pages: [4])) == nil)
  }

  @Test func progressivePDFHasOnePagePerLayer() throws {
    let document = Document()
    let page = document.pages[0]
    page.add(stroke(y: 100))
    _ = page.addLayer()
    page.add(stroke(y: 300))
    _ = page.addLayer()
    document.addPage()
    let data = try #require(
      PDFExporter.export(document, options: ExportOptions(progressiveLayers: true)))
    // Three layers on the first page, one on the second.
    #expect(PDFDocument(data: data)?.pageCount == 4)
  }

  // MARK: Images

  @Test func pngResolutionFollowsTheDPI() throws {
    let document = Document()
    let files = try #require(
      ImageExporter.images(of: document, format: .png, options: ExportOptions(dpi: 72)))
    let source = try #require(CGImageSourceCreateWithData(files[0].data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(Double(image.width) == document.pages[0].size.width.rounded(.up))
  }

  @Test func noBackgroundGivesATransparentPage() throws {
    let document = Document()
    let files = try #require(
      ImageExporter.images(
        of: document, format: .png, options: ExportOptions(background: .none, dpi: 72)))
    let source = try #require(CGImageSourceCreateWithData(files[0].data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(image.alphaInfo != .none && image.alphaInfo != .noneSkipLast)
    let provider = try #require(image.dataProvider?.data)
    #expect(CFDataGetBytePtr(provider)?[3] == 0)
  }

  @Test func noRulingDropsThePatternButKeepsThePaperColor() throws {
    let document = Document()
    document.pages[0].setBackground(
      PageBackground(style: .grid, paperColor: [1, 1, 0.5, 1], spacing: 20))
    let options = ExportOptions(background: .noRuling, dpi: 72)
    let files = try #require(ImageExporter.images(of: document, format: .png, options: options))
    let source = try #require(CGImageSourceCreateWithData(files[0].data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try #require(
      CGContext(
        data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    // A grid line would sit at x = 20; with no ruling every pixel is the paper color.
    for x in [0, 19, 20, 21, 40] {
      #expect(pixels[x * 4] > 250 && pixels[x * 4 + 2] < 140 && pixels[x * 4 + 2] > 120)
    }
  }

  @Test func progressiveImagesAddOneLayerAtATime() throws {
    let document = Document()
    let page = document.pages[0]
    page.add(stroke(y: 100))
    _ = page.addLayer()
    page.add(stroke(y: 300))
    let progressive = try #require(
      ImageExporter.images(
        of: document, format: .svg, options: ExportOptions(progressiveLayers: true)))
    #expect(progressive.count == 2)
    let first = String(decoding: progressive[0].data, as: UTF8.self)
    let second = String(decoding: progressive[1].data, as: UTF8.self)
    #expect(first.components(separatedBy: "<g id=\"layer-").count == 2)
    #expect(second.components(separatedBy: "<g id=\"layer-").count == 3)
    let alone = try #require(
      ImageExporter.images(of: document, format: .svg, layersAlone: true))
    let last = String(decoding: alone[1].data, as: UTF8.self)
    #expect(last.components(separatedBy: "<g id=\"layer-").count == 2)
  }

  @Test func imageNamesFollowThePagesAndSelection() throws {
    let files = try #require(
      ImageExporter.images(
        of: documentOfThreePages(), format: .png, options: ExportOptions(pages: [1, 2])))
    #expect(files.map(\.name) == ["Page 2.png", "Page 3.png"])
  }

  @Test func svgHasTextLines() throws {
    let document = Document()
    document.pages[0].add(
      TextBox(text: "Hello <world>\nSecond", x: 50, y: 60, width: 200, size: 14, isBold: true))
    let svg = try #require(ImageExporter.svg(of: document.pages[0]))
    #expect(svg.contains(">Hello &lt;world&gt;</text>"))
    #expect(svg.contains(">Second</text>"))
    #expect(svg.contains("font-weight=\"bold\""))
    #expect(svg.contains("font-size=\"14\""))
  }

  @Test func svgEmbedsPictures() throws {
    let document = Document()
    let page = document.pages[0]
    let png = try #require(
      ImageExporter.png(of: Page(), scale: 0.1, images: { _ in nil }))
    _ = try #require(document.insertImage(data: png, on: page))
    let svg = try #require(
      ImageExporter.svg(of: page, images: document.image(named:), formulas: { _ in nil }))
    #expect(svg.contains("data:image/png;base64,"))
  }

  @Test func noBackgroundSvgHasNoPaper() throws {
    let svg = try #require(ImageExporter.svg(of: Page(), background: .none))
    #expect(!svg.contains("<rect"))
    #expect(!svg.contains("<image"))
  }

  // MARK: Hidden paper

  @Test func hiddenPaperDrawsPlainWhite() throws {
    let size = PageSize(width: 100, height: 100)
    let paper = PageBackground(style: .grid, paperColor: [0.5, 0.5, 0.5, 1], spacing: 10)
    var hidden = paper
    hidden.isHidden = true
    let image = try #require(
      StrokeRenderer.makeImage(size: size) {
        BackgroundRenderer.drawPaper(hidden, pdfPage: nil, size: size, in: $0)
      })
    let data = try #require(image.dataProvider?.data)
    let bytes = try #require(CFDataGetBytePtr(data))
    #expect(bytes[0] == 255 && bytes[1] == 255 && bytes[2] == 255)
    #expect(hidden.whiteoutColor() == PageBackground.whitePaper)
  }

  @Test func hiddenPaperSurvivesSaving() throws {
    let document = Document()
    var paper = PageBackground(style: .isometricDots)
    paper.isHidden = true
    document.pages[0].setBackground(paper)
    let loaded = try Document(fileWrapper: document.fileWrapper())
    #expect(loaded.pages[0].background == paper)
    #expect(loaded.pages[0].background.isHidden)
  }

  @Test func shownPaperWritesNoHiddenKey() throws {
    let wrapper = try Document().fileWrapper()
    let data = try #require(wrapper.fileWrappers?["document.json"]?.regularFileContents)
    #expect(!String(decoding: data, as: UTF8.self).contains("hidden"))
  }
}
