import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import KakimoKit

@MainActor
struct ImageExportTests {
  private func stroke(y: Double = 100) -> Stroke {
    Stroke(
      points: (0..<20).map { StrokePoint(x: 100 + Double($0) * 10, y: y, time: Double($0) / 100) }
    )
  }

  /// The RGBA bytes of a decoded PNG, and its size.
  private func decode(_ data: Data) throws -> (pixels: [UInt8], width: Int, height: Int) {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = try #require(
      CGContext(
        data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return (pixels, image.width, image.height)
  }

  /// The pixel at a page position (top-left origin) of a 1 pixel per point image.
  private func pixel(_ image: (pixels: [UInt8], width: Int, height: Int), x: Int, y: Int)
    -> [UInt8]
  {
    // Bitmap memory starts at the top row.
    let i = (y * image.width + x) * 4
    return Array(image.pixels[i..<(i + 4)])
  }

  /// The most opaque, darkest pixel in a column around a page position: ink is a few points
  /// wide, so it need not cover the exact pixel.
  private func inkNear(_ image: (pixels: [UInt8], width: Int, height: Int), x: Int, y: Int)
    -> (alpha: UInt8, red: UInt8)
  {
    let column = (y - 3...y + 3).map { pixel(image, x: x, y: $0) }
    return (column.map { $0[3] }.max() ?? 0, column.map { $0[0] }.min() ?? 255)
  }

  @Test func pngHasThePageSizeTimesTheScale() throws {
    let page = Page()
    let image = try decode(
      try #require(ImageExporter.png(of: page, scale: 1, images: { _ in nil })))
    #expect(image.width == Int(page.size.width.rounded(.up)))
    #expect(image.height == Int(page.size.height.rounded(.up)))
  }

  @Test func pagePNGHasWhitePaperAndBlackInk() throws {
    let page = Page()
    page.add(stroke())
    let image = try decode(
      try #require(ImageExporter.png(of: page, scale: 1, images: { _ in nil })))
    #expect(pixel(image, x: 10, y: 10) == [255, 255, 255, 255])
    #expect(inkNear(image, x: 150, y: 100).red < 80)
    #expect(pixel(image, x: 150, y: 300) == [255, 255, 255, 255])
  }

  @Test func layerPNGIsTransparentWithOnlyThatLayersInk() throws {
    let page = Page()
    page.add(stroke(y: 100))
    let second = page.addLayer()
    page.add(stroke(y: 300))
    let first = try #require(page.layers.first)
    let image = try decode(
      try #require(
        ImageExporter.png(of: page, scope: .layer(first.id), scale: 1, images: { _ in nil })))
    #expect(pixel(image, x: 10, y: 10)[3] == 0)
    #expect(inkNear(image, x: 150, y: 100).alpha > 150)
    #expect(inkNear(image, x: 150, y: 300).alpha == 0)
    #expect(second.id != first.id)
  }

  @Test func hiddenLayersAreLeftOutOfThePage() throws {
    let page = Page()
    page.add(stroke())
    let id = try #require(page.layers.first?.id)
    #expect(page.setLayerVisible(false, for: id))
    let image = try decode(
      try #require(ImageExporter.png(of: page, scale: 1, images: { _ in nil })))
    #expect(inkNear(image, x: 150, y: 100).red == 255)
  }

  @Test func missingLayerExportsNothing() {
    let page = Page()
    #expect(ImageExporter.png(of: page, scope: .layer(UUID()), images: { _ in nil }) == nil)
    #expect(ImageExporter.svg(of: page, scope: .layer(UUID())) == nil)
  }

  @Test func svgStrokesAreVectorPaths() throws {
    let page = Page()
    page.add(stroke())
    page.add(stroke(y: 200))
    let svg = try #require(ImageExporter.svg(of: page))
    #expect(svg.hasPrefix("<?xml"))
    #expect(svg.contains("<svg xmlns=\"http://www.w3.org/2000/svg\""))
    #expect(svg.components(separatedBy: "<path d=\"M").count - 1 == 2)
    #expect(svg.contains("fill=\"#000000\""))
    // Plain paper is a rectangle, not a picture.
    #expect(!svg.contains("<image"))
    #expect(svg.contains("<rect width="))
  }

  @Test func svgGroupsStrokesByLayerAndSkipsHiddenOnes() throws {
    let page = Page()
    page.add(stroke())
    let hidden = page.addLayer(named: "Notes & <more>")
    page.add(stroke(y: 200))
    #expect(page.setLayerVisible(false, for: hidden.id))
    let svg = try #require(ImageExporter.svg(of: page))
    #expect(svg.components(separatedBy: "<g id=").count - 1 == 1)
    let only = try #require(ImageExporter.svg(of: page, scope: .layer(hidden.id)))
    #expect(only.contains("data-name=\"Notes &amp; &lt;more&gt;\""))
    #expect(only.components(separatedBy: "<path d=").count - 1 == 1)
    #expect(!only.contains("<rect width="))
  }

  @Test func svgKeepsPatternedPaperAndHighlights() throws {
    let page = Page(background: PageBackground(style: .grid))
    page.add(Highlight(rects: [CGRect(x: 10, y: 20, width: 100, height: 14)]))
    let svg = try #require(ImageExporter.svg(of: page))
    #expect(svg.contains("<image"))
    #expect(svg.contains("mix-blend-mode:multiply"))
  }

  @Test func exportsDrawEachStrokeWithItsOwnPen() throws {
    let red = Pen(color: [1, 0, 0, 0.5], width: 6, fill: 0.25)
    let page = Page(size: PageSize(width: 400, height: 300))
    page.add(
      Stroke(
        points: [
          StrokePoint(x: 100, y: 100), StrokePoint(x: 300, y: 100, time: 0.1),
          StrokePoint(x: 300, y: 250, time: 0.2),
        ], pen: red, isPolyline: true))
    page.add(Stroke(points: stroke(y: 50).points, pen: .highlighter))
    let svg = try #require(ImageExporter.svg(of: page))
    #expect(svg.contains("fill=\"#ff0000\" fill-opacity=\"0.25\""))
    #expect(svg.contains("fill=\"#ff0000\" fill-opacity=\"0.5\""))
    #expect(svg.components(separatedBy: "mix-blend-mode:multiply").count - 1 == 1)

    let image = try decode(
      try #require(ImageExporter.png(of: page, scale: 1, images: { _ in nil })))
    let ink = pixel(image, x: 200, y: 100)
    #expect(ink[0] > 200 && ink[1] < 200 && ink[2] < 200)
  }
}
