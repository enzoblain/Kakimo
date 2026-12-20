import Foundation
import Testing

@testable import KakimoKit

struct GeneralSettingsTests {
  @Test func extraScrollIsClamped() {
    #expect(GeneralSettings(extraScroll: -5).extraScroll == 0)
    #expect(GeneralSettings(extraScroll: 99_999).extraScroll == 2000)
  }

  @Test func oldSavedDataKeepsDefaults() throws {
    let data = Data(#"{"autoAddsLastPage":true}"#.utf8)
    let decoded = try JSONDecoder().decode(GeneralSettings.self, from: data)
    #expect(decoded.autoAddsLastPage && !decoded.reopensLastDocument)
    #expect(decoded.nightPaper == [0, 0, 0, 1])
  }

  @Test func customSizeConvertsUnitsAndRejectsAbsurdOnes() {
    let a4 = PageSize(width: 210, height: 297, unit: .millimetres)
    #expect(a4 != nil && abs(a4!.width - PageSize.a4.width) < 0.001)
    #expect(PageSize(width: 8.5, height: 11, unit: .inches) == .letter)
    #expect(PageSize(width: 0, height: 10, unit: .centimetres) == nil)
    #expect(PageSize(width: .infinity, height: 10, unit: .points) == nil)
  }

  @Test func palettesRoundTripThroughGIMPFiles() throws {
    let text = ColorPalette.gpl(ColorPalette.defaults)
    let back = try #require(ColorPalette.parseGPL(text))
    #expect(back.map(\.name) == ColorPalette.defaults.map(\.name))
    #expect(zip(back, ColorPalette.defaults).allSatisfy { abs($0.color[0] - $1.color[0]) < 0.003 })
    #expect(ColorPalette.parseGPL("not a palette") == nil)
    #expect(ColorPalette.parseGPL("GIMP Palette\n#\n10 20 30\n")?.first?.name == "#0A141E")
  }

  @Test func resizingCanScaleLineWidth() {
    let stroke = Stroke(
      points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 10, y: 10, time: 0.1)], pen: Pen())
    let transform = StrokeTransform(scaleX: 2, scaleY: 2)
    #expect(stroke.transformed(by: transform).pen.width == stroke.pen.width)
    #expect(stroke.transformed(by: transform, scalingWidth: true).pen.width == stroke.pen.width * 2)
  }

  @Test func layoutsRoundTripThroughTheirStorageKey() {
    for layout in [PageLayout.single, .pairs, .horizontal, .columns(3), .rows(2)] {
      #expect(PageLayout(storageKey: layout.storageKey) == layout)
    }
    #expect(PageLayout(storageKey: "bogus") == nil)
    #expect(PageLayout(storageKey: "columns:x") == nil)
  }
}
