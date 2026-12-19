import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import KakimoKit

@Suite struct StrokeRendererTests {
  /// An S-shaped stroke whose pressure rises then falls, so the reference shows both the
  /// smoothing and the width change.
  static func fixedStroke() -> Stroke {
    var stroke = Stroke()
    let count = 40
    for i in 0..<count {
      let t = Double(i) / Double(count - 1)
      stroke.append(
        StrokePoint(
          x: 20 + 160 * t, y: 50 + 30 * sin(t * 2 * .pi),
          pressure: sin(t * .pi), time: t))
    }
    return stroke
  }

  static let pageSize = PageSize(width: 200, height: 100)

  static func render(_ strokes: [Stroke]) throws -> CGImage {
    try #require(
      StrokeRenderer.makeImage(size: pageSize, scale: 2) {
        StrokeRenderer.draw(strokes, pen: Pen(width: 4), in: $0)
      })
  }

  static func pixels(of image: CGImage) -> [UInt8] {
    var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
    guard
      let context = CGContext(
        data: &data, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return data }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return data
  }

  @Test func fixedStrokeMatchesReference() throws {
    let url = try #require(
      Bundle.module.url(
        forResource: "pen-reference", withExtension: "png", subdirectory: "Resources"))
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let reference = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let image = try Self.render([Self.fixedStroke()])
    #expect(image.width == reference.width && image.height == reference.height)

    // Anti-aliasing may differ by a few levels between OS releases: count only real changes.
    let actual = Self.pixels(of: image)
    let expected = Self.pixels(of: reference)
    let differing = zip(actual, expected).filter { abs(Int($0) - Int($1)) > 24 }.count
    #expect(differing < actual.count / 1000)
  }

  @Test func inkFollowsPressure() throws {
    let image = try Self.render([Self.fixedStroke()])
    let data = Self.pixels(of: image)
    func darkRows(atX x: Int) -> Int {
      (0..<image.height).filter { data[($0 * image.width + x) * 4] < 128 }.count
    }
    // Pressure is highest mid-stroke and lowest near the ends.
    #expect(darkRows(atX: 200) > darkRows(atX: 50))
  }

  @Test func singlePointIsADot() throws {
    let dot = Stroke(points: [StrokePoint(x: 100, y: 50)])
    let data = Self.pixels(of: try Self.render([dot]))
    #expect(data[(100 * 400 + 200) * 4] < 64)
  }

  @Test func emptyStrokeDrawsNothing() throws {
    let data = Self.pixels(of: try Self.render([Stroke()]))
    #expect(data.allSatisfy { $0 == 255 })
  }

  @Test func frameTimeOfFiveHundredStrokesStaysUnderEightMilliseconds() throws {
    var strokes: [Stroke] = []
    for s in 0..<500 {
      var stroke = Stroke()
      let originX = Double(s % 25) * 22
      let originY = Double(s / 25) * 40
      for i in 0..<60 {
        let t = Double(i) / 59
        stroke.append(
          StrokePoint(
            x: originX + 20 * t, y: originY + 15 * sin(t * 6), pressure: 0.3 + 0.6 * t,
            time: t))
      }
      strokes.append(stroke)
    }
    let size = PageSize.a4
    let pen = Pen()
    var samples: [Double] = []
    for _ in 0..<20 {
      // Only the drawing is timed: the bitmap is made once, as a view's backing store is.
      let context = try #require(
        CGContext(
          data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
          bytesPerRow: 0,
          space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      let clock = ContinuousClock()
      let start = clock.now
      StrokeRenderer.draw(strokes, pen: pen, in: context)
      let elapsed = clock.now - start
      samples.append(
        Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000)
    }
    samples.sort()
    let median = samples[samples.count / 2]
    print("Frame time, 500 strokes on A4: median \(median) ms, best \(samples[0]) ms")
    // Debug builds are several times slower: they log the time but cannot judge it.
    #if !DEBUG
      #expect(median < 8)
    #endif
  }
}
