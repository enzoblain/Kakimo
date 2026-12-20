import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import KakimoKit

@Suite struct StrokeStyleTests {
  static let pageSize = PageSize(width: 200, height: 100)

  /// A straight horizontal stroke at `y`, from x = 20 to x = 180.
  static func line(y: Double, pen: Pen) -> Stroke {
    Stroke(
      points: (0...16).map { StrokePoint(x: 20 + Double($0) * 10, y: y, time: Double($0)) },
      pen: pen)
  }

  /// A square drawn clockwise, nearly closed, from (60, 20) to (140, 80).
  static func square(pen: Pen) -> Stroke {
    let corners = [(60.0, 20.0), (140, 20), (140, 80), (60, 80), (60, 24)]
    var points: [StrokePoint] = []
    for (a, b) in zip(corners, corners.dropFirst()) {
      for step in 0..<8 {
        let t = Double(step) / 8
        points.append(
          StrokePoint(
            x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t, time: Double(points.count)))
      }
    }
    return Stroke(points: points, pen: pen)
  }

  static func render(_ strokes: [Stroke]) throws -> CGImage {
    try #require(
      StrokeRenderer.makeImage(size: pageSize, scale: 2) {
        StrokeRenderer.draw(strokes, in: $0)
      })
  }

  /// The red, green and blue of the pixel under page point (x, y).
  static func pixel(_ data: [UInt8], image: CGImage, x: Double, y: Double) -> [Int] {
    let offset = (Int(y * 2) * image.width + Int(x * 2)) * 4
    return [Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2])]
  }

  @Test func solidLineHasNoGap() throws {
    let image = try Self.render([Self.line(y: 50, pen: Pen(width: 3))])
    let data = StrokeRendererTests.pixels(of: image)
    for x in stride(from: 25.0, to: 175, by: 1) {
      #expect(Self.pixel(data, image: image, x: x, y: 50)[0] < 64)
    }
  }

  @Test(arguments: [Pen.Dash.dashed, .dotted, .dashDot])
  func dashedLinesHaveGapsAndInk(dash: Pen.Dash) throws {
    let image = try Self.render([Self.line(y: 50, pen: Pen(width: 3, dash: dash))])
    let data = StrokeRendererTests.pixels(of: image)
    let row = stride(from: 25.0, to: 175, by: 1).map {
      Self.pixel(data, image: image, x: $0, y: 50)[0]
    }
    #expect(row.contains { $0 < 64 })
    #expect(row.contains { $0 > 200 })
  }

  @Test func dotsAreSpacedByTheirWidth() throws {
    // Dots 4 points wide, one every 8 points: a 160 point line holds about 20 of them.
    let image = try Self.render([Self.line(y: 50, pen: Pen(width: 4, dash: .dotted))])
    let data = StrokeRendererTests.pixels(of: image)
    var inks = 0
    var wasInk = false
    for x in stride(from: 15.0, to: 185, by: 0.5) {
      let ink = Self.pixel(data, image: image, x: x, y: 50)[0] < 128
      if ink && !wasInk { inks += 1 }
      wasInk = ink
    }
    #expect((19...21).contains(inks), "\(inks) dots")
  }

  @Test func opacityLightensInk() throws {
    let opaque = try Self.render([Self.line(y: 50, pen: Pen(width: 6))])
    let half = try Self.render([Self.line(y: 50, pen: Pen(color: [0, 0, 0, 0.5], width: 6))])
    let a = Self.pixel(StrokeRendererTests.pixels(of: opaque), image: opaque, x: 100, y: 50)[0]
    let b = Self.pixel(StrokeRendererTests.pixels(of: half), image: half, x: 100, y: 50)[0]
    #expect(a < 8)
    #expect((100...155).contains(b))
  }

  @Test func fillPaintsTheEnclosedArea() throws {
    let plain = try Self.render([Self.square(pen: Pen(color: [0, 0, 1, 1], width: 2))])
    let filled = try Self.render([Self.square(pen: Pen(color: [0, 0, 1, 1], width: 2, fill: 0.4))])
    let inPlain = Self.pixel(StrokeRendererTests.pixels(of: plain), image: plain, x: 100, y: 50)
    let inFilled = Self.pixel(StrokeRendererTests.pixels(of: filled), image: filled, x: 100, y: 50)
    let outside = Self.pixel(StrokeRendererTests.pixels(of: filled), image: filled, x: 20, y: 50)
    #expect(inPlain == [255, 255, 255])
    #expect(inFilled[0] < 200 && inFilled[2] > 200)
    #expect(outside == [255, 255, 255])
  }

  @Test func highlighterKeepsInkUnderneathVisible() throws {
    let ink = Stroke(
      points: [StrokePoint(x: 20, y: 50), StrokePoint(x: 180, y: 50)], pen: Pen(width: 4))
    let marker = Stroke(
      points: [StrokePoint(x: 20, y: 50), StrokePoint(x: 180, y: 50)], pen: .highlighter)
    let image = try Self.render([ink, marker])
    let data = StrokeRendererTests.pixels(of: image)
    let over = Self.pixel(data, image: image, x: 100, y: 50)
    let beside = Self.pixel(data, image: image, x: 100, y: 53)
    #expect(over[0] < 64)  // black text under a yellow marker stays dark
    #expect(beside[2] < 160 && beside[0] > 200)  // the marker itself is a translucent yellow
  }

  @Test func highlighterIgnoresPressure() throws {
    var light = Stroke(pen: .highlighter)
    var hard = Stroke(pen: .highlighter)
    for x in [20.0, 100, 180] {
      light.append(StrokePoint(x: x, y: 50, pressure: 0.1))
      hard.append(StrokePoint(x: x, y: 50, pressure: 1))
    }
    let a = StrokeRendererTests.pixels(of: try Self.render([light]))
    let b = StrokeRendererTests.pixels(of: try Self.render([hard]))
    #expect(a == b)
  }

  @Test func whiteoutHidesInkUnderneath() throws {
    let ink = Self.line(y: 50, pen: Pen(width: 4))
    let cover = Stroke(
      points: [StrokePoint(x: 80, y: 50), StrokePoint(x: 120, y: 50)], pen: .whiteout)
    let image = try Self.render([ink, cover])
    let data = StrokeRendererTests.pixels(of: image)
    #expect(Self.pixel(data, image: image, x: 100, y: 50) == [255, 255, 255])
    #expect(Self.pixel(data, image: image, x: 40, y: 50)[0] < 64)
  }

  @Test func whiteoutIsWhiteWhateverItsColor() throws {
    let cover = Stroke(
      points: [StrokePoint(x: 80, y: 50), StrokePoint(x: 120, y: 50)],
      pen: Pen(kind: .whiteout, color: [1, 0, 0, 0.3], width: 12))
    let image = try Self.render([cover])
    #expect(
      Self.pixel(StrokeRendererTests.pixels(of: image), image: image, x: 100, y: 50)
        == [255, 255, 255])
  }

  @Test func whiteoutPaintsThePaperColor() throws {
    let paper = PageBackground(paperColor: [1, 0.8, 0.6, 1])
    let cover = Stroke(
      points: [StrokePoint(x: 80, y: 50), StrokePoint(x: 120, y: 50)], pen: .whiteout)
    let image = try #require(
      StrokeRenderer.makeImage(size: Self.pageSize, scale: 2) {
        StrokeRenderer.draw([cover], in: $0, whiteout: paper.whiteoutColor())
      })
    #expect(
      Self.pixel(StrokeRendererTests.pixels(of: image), image: image, x: 100, y: 50)
        == [255, 204, 153])
  }

  @Test func whiteoutColorIsTheOpaquePaperOrWhiteUnderAPDF() {
    let paper = PageBackground(paperColor: [0.2, 0.3, 0.4, 0.5])
    #expect(paper.whiteoutColor() == [0.2, 0.3, 0.4, 1])
    #expect(paper.whiteoutColor(showsPDF: true) == PageBackground.whitePaper)
  }

  @Test func partialErasureKeepsTheStyle() {
    let pen = Pen(color: [1, 0, 0, 1], width: 3, dash: .dashed, fill: 0.2)
    let pieces = Eraser(mode: .partial, radius: 5).erase(
      [Self.line(y: 50, pen: pen)], from: (100, 50), to: (100, 50))
    #expect(pieces.count == 2)
    #expect(pieces.allSatisfy { $0.pen == pen })
  }

  @Test func strokeStyleSurvivesSaving() throws {
    let stroke = Self.square(
      pen: Pen(
        kind: .highlighter, color: [0.2, 0.4, 0.6, 0.5], width: 9, dash: .dashDot, fill: 0.3)
    )
    let decoded = try JSONDecoder().decode(
      Stroke.self, from: JSONEncoder().encode(stroke))
    #expect(decoded == stroke)
  }

  @Test func oldPenWithoutStyleFieldsLoads() throws {
    let json = #"{"color":[0,0,0,1],"width":2,"minimumPressureWidth":0.25}"#
    let pen = try JSONDecoder().decode(Pen.self, from: Data(json.utf8))
    #expect(pen.kind == .pen && pen.dash == .solid && pen.fill == 0)
  }

  @Test func malformedColorIsRejected() {
    let json = #"{"color":[0,0],"width":2,"minimumPressureWidth":0.25}"#
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(Pen.self, from: Data(json.utf8))
    }
  }

  @Test func defaultToolIsThinBlackInk() {
    #expect(Pen.standard == Pen())
    #expect(Pen.standard.kind == .pen && Pen.standard.opacity == 1)
  }

  @Test func paletteColorsAreValidAndDistinct() {
    let colors = ColorPalette.swatches.map(\.color)
    #expect(colors.allSatisfy { $0.count == 4 && $0.allSatisfy { (0...1).contains($0) } })
    #expect(Set(colors).count == colors.count)
  }

  @Test func laserTrailFadesAndDisappears() throws {
    var laser = LaserPointer(fadeDuration: 0.5)
    laser.move(to: .init(x: 10, y: 10, time: 0))
    laser.move(to: .init(x: 20, y: 10, time: 0.2))
    #expect(laser.isVisible(at: 0.4))
    #expect(!laser.isVisible(at: 0.8))
    laser.move(to: .init(x: 30, y: 10, time: 0.6))
    #expect(laser.trail.count == 2)  // the first sample, 0.6 s old, is gone

    let image = try #require(
      StrokeRenderer.makeImage(size: Self.pageSize, scale: 1) {
        laser.draw(at: 0.6, in: $0)
      })
    let data = StrokeRendererTests.pixels(of: image)
    #expect(data[(10 * image.width + 30) * 4 + 1] < 100)  // the dot is red, not white
  }

  // MARK: Snapshot

  /// Every style on one page, compared to a stored reference. Set `KAKIMO_RECORD_SNAPSHOTS=1`
  /// to rewrite the reference after an intended change.
  @Test func everyStyleMatchesReference() throws {
    var strokes: [Stroke] = []
    let styles: [Pen] = [
      Pen(width: 3), Pen(width: 3, dash: .dashed), Pen(width: 3, dash: .dotted),
      Pen(width: 3, dash: .dashDot), Pen(color: [0.9, 0.1, 0.1, 0.5], width: 6),
    ]
    for (i, pen) in styles.enumerated() {
      strokes.append(Self.line(y: 12 + Double(i) * 10, pen: pen))
    }
    strokes.append(Self.square(pen: Pen(color: [0, 0.4, 1, 1], width: 2, fill: 0.3)))
    strokes.append(Self.line(y: 55, pen: .highlighter))
    strokes.append(Self.line(y: 90, pen: Pen(width: 4)))
    strokes.append(
      Stroke(points: [StrokePoint(x: 90, y: 90), StrokePoint(x: 110, y: 90)], pen: .whiteout))
    let image = try Self.render(strokes)

    let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Resources")
    let referenceURL = resources.appendingPathComponent("styles-reference.png")
    if ProcessInfo.processInfo.environment["KAKIMO_RECORD_SNAPSHOTS"] != nil {
      let destination = try #require(
        CGImageDestinationCreateWithURL(
          referenceURL as CFURL, UTType.png.identifier as CFString, 1, nil))
      CGImageDestinationAddImage(destination, image, nil)
      #expect(CGImageDestinationFinalize(destination))
      return
    }
    let url = try #require(
      Bundle.module.url(
        forResource: "styles-reference", withExtension: "png", subdirectory: "Resources"))
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let reference = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(image.width == reference.width && image.height == reference.height)
    let actual = StrokeRendererTests.pixels(of: image)
    let expected = StrokeRendererTests.pixels(of: reference)
    let differing = zip(actual, expected).filter { abs(Int($0) - Int($1)) > 24 }.count
    #expect(differing < actual.count / 1000)
  }
}
