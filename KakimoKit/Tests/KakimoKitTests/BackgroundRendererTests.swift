import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import KakimoKit

@Suite struct BackgroundRendererTests {
  static let size = PageSize(width: 200, height: 100)
  static let zooms = [0.25, 0.5, 1, 2, 4]

  static func background(_ style: PageBackground.Style) -> PageBackground {
    PageBackground(style: style, spacing: 20)
  }

  static func render(_ background: PageBackground, zoom: Double = 1) throws -> CGImage {
    try #require(
      StrokeRenderer.makeImage(size: size, scale: zoom) {
        BackgroundRenderer.draw(background, size: size, in: $0, zoom: zoom)
      })
  }

  /// The number of pixels that are not the paper color.
  static func inkedPixels(_ image: CGImage, paper: [UInt8]) -> Int {
    let data = StrokeRendererTests.pixels(of: image)
    var count = 0
    for index in stride(from: 0, to: data.count, by: 4) {
      var differs = false
      for channel in 0..<3 {
        let difference: Int = Int(data[index + channel]) - Int(paper[channel])
        if abs(difference) > 8 { differs = true }
      }
      if differs { count += 1 }
    }
    return count
  }

  @Test(arguments: PageBackground.Style.allCases)
  func matchesReference(style: PageBackground.Style) throws {
    let image = try Self.render(Self.background(style))
    let name = "background-\(style.rawValue)"
    if ProcessInfo.processInfo.environment["KAKIMO_RECORD_SNAPSHOTS"] != nil {
      let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Resources/\(name).png")
      let destination = try #require(
        CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
      CGImageDestinationAddImage(destination, image, nil)
      #expect(CGImageDestinationFinalize(destination))
      return
    }
    let url = try #require(
      Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Resources"))
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let reference = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(image.width == reference.width && image.height == reference.height)
    let actual = StrokeRendererTests.pixels(of: image)
    let expected = StrokeRendererTests.pixels(of: reference)
    let differing = zip(actual, expected).filter { abs(Int($0) - Int($1)) > 24 }.count
    #expect(differing < actual.count / 1000)
  }

  @Test func plainPaperIsUniform() throws {
    let image = try Self.render(.plain)
    #expect(Self.inkedPixels(image, paper: [255, 255, 255]) == 0)
  }

  @Test(arguments: PageBackground.Style.allCases.filter { $0 != .plain }, zooms)
  func patternShowsAtEveryZoom(style: PageBackground.Style, zoom: Double) throws {
    let image = try Self.render(Self.background(style), zoom: zoom)
    #expect(Self.inkedPixels(image, paper: [255, 255, 255]) > 0)
  }

  @Test func paperColorFillsThePage() throws {
    let paper = PageBackground(paperColor: [1, 0.96, 0.8, 1])
    let data = StrokeRendererTests.pixels(of: try Self.render(paper))
    #expect(data[0] == 255 && abs(Int(data[1]) - 245) <= 1 && abs(Int(data[2]) - 204) <= 1)
  }

  @Test func marginLineAddsToTheRulingWhenItFits() throws {
    func inked(_ style: PageBackground.Style, spacing: Double) throws -> Int {
      let background = PageBackground(style: style, spacing: spacing)
      return Self.inkedPixels(try Self.render(background), paper: [255, 255, 255])
    }
    // Eight spacings in: at 10 points the margin is on the page, at 30 points it is not.
    #expect(try inked(.ruledWithMargin, spacing: 10) > inked(.ruled, spacing: 10))
    #expect(try inked(.ruledWithMargin, spacing: 30) == inked(.ruled, spacing: 30))
  }

  @Test func patternTooDenseForTheScreenIsDropped() throws {
    // 20-point spacing at 5 % zoom would be one device pixel: a smear, so only paper remains.
    let image = try Self.render(Self.background(.grid), zoom: 0.05)
    #expect(Self.inkedPixels(image, paper: [255, 255, 255]) == 0)
  }

  @Test func dirtyRectLeavesTheRestUntouched() throws {
    let background = Self.background(.grid)
    let image = try #require(
      StrokeRenderer.makeImage(size: Self.size) {
        BackgroundRenderer.draw(
          background, size: Self.size, in: $0, dirtyRect: CGRect(x: 0, y: 0, width: 80, height: 100)
        )
      })
    let data = StrokeRendererTests.pixels(of: image)
    // The right half was not asked for: still the bitmap's white.
    let rightHalf = (0..<image.height).flatMap { row in
      (90..<image.width).map { data[(row * image.width + $0) * 4] }
    }
    #expect(rightHalf.allSatisfy { $0 == 255 })
  }
}
