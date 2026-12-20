import Foundation
import Testing

@testable import KakimoKit

@Suite struct DrawingSettingsTests {
  @Test func pressureFollowsTheSettings() {
    var settings = DrawingSettings(minimumPressure: 0.1, pressureMultiplier: 2)
    #expect(settings.adjustedPressure(0.3) == 0.6)
    #expect(settings.adjustedPressure(0.9) == 1)
    #expect(settings.adjustedPressure(0) == 0.1)
    settings.pressureSensitivity = false
    #expect(settings.adjustedPressure(0.2) == 1)
  }

  @Test func averagingSteadiesTheNewestPoint() {
    let settings = DrawingSettings(smoothing: .average, smoothingBuffer: 2)
    let points = [StrokePoint(x: 0, y: 0), StrokePoint(x: 10, y: 20, pressure: 0.5)]
    let smoothed = settings.smoothed(points)
    #expect(smoothed?.x == 5 && smoothed?.y == 10)
    #expect(smoothed?.pressure == 0.5)
  }

  @Test func gaussianWeighsTheNewestMore() {
    let average = DrawingSettings(smoothing: .average, smoothingBuffer: 6)
    let gaussian = DrawingSettings(smoothing: .gaussian, smoothingBuffer: 6)
    let points = (0..<6).map { StrokePoint(x: Double($0) * 10, y: 0) }
    #expect(gaussian.smoothed(points)!.x > average.smoothed(points)!.x)
  }

  @Test func offLeavesPointsAlone() {
    let points = [StrokePoint(x: 0, y: 0), StrokePoint(x: 10, y: 20)]
    #expect(DrawingSettings().smoothed(points) == points.last)
    #expect(DrawingSettings().smoothed([]) == nil)
  }

  @Test func deadzoneSkipsNearbyPoints() {
    let settings = DrawingSettings(deadzone: 3)
    let last = StrokePoint(x: 0, y: 0)
    #expect(!settings.keeps(StrokePoint(x: 1, y: 1), after: last))
    #expect(settings.keeps(StrokePoint(x: 3, y: 0), after: last))
    #expect(settings.keeps(StrokePoint(x: 0, y: 0), after: nil))
  }

  @Test func filterDropsOnlyShortQuickStrokes() {
    let tap = Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 1, y: 0, time: 0.05)])
    let slow = Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 1, y: 0, time: 1)])
    let long = Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 50, y: 0, time: 0.05)])
    var settings = DrawingSettings()
    #expect(!settings.drops(tap))
    settings.filtersShortStrokes = true
    #expect(settings.drops(tap))
    #expect(!settings.drops(slow))
    #expect(!settings.drops(long))
  }

  @Test func decodingKeepsDefaultsForMissingFields() throws {
    let decoded = try JSONDecoder().decode(
      DrawingSettings.self, from: Data(#"{"smoothing":"average"}"#.utf8))
    #expect(decoded.smoothing == .average)
    #expect(decoded.pressureSensitivity && decoded.cursor == .dot)
  }

  @Test func presetsAreAscending() {
    for sizes in [ToolSizes.pen, ToolSizes.highlighter, ToolSizes.eraser] {
      #expect(sizes.count == ToolSizes.titles.count && sizes == sizes.sorted())
    }
  }
}
