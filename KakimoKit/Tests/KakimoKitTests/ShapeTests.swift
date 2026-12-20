import Foundation
import Testing

@testable import KakimoKit

struct ShapeBuilderTests {
  private func point(_ x: Double, _ y: Double, time: Double = 0) -> StrokePoint {
    StrokePoint(x: x, y: y, time: time)
  }

  @Test func coincidentPointsDrawNothing() {
    for shape in ShapeKind.allCases {
      #expect(ShapeBuilder.stroke(shape, from: point(5, 5), to: point(5, 5)) == nil)
    }
  }

  @Test func lineHasTwoPoints() throws {
    let stroke = try #require(ShapeBuilder.stroke(.line, from: point(0, 0), to: point(10, 5)))
    #expect(stroke.points.map(\.x) == [0, 10])
    #expect(stroke.points.map(\.y) == [0, 5])
  }

  @Test func rectangleIsClosedThroughTheFourCorners() throws {
    let stroke = try #require(
      ShapeBuilder.stroke(.rectangle, from: point(10, 10), to: point(30, 20)))
    #expect(stroke.points.count == 5)
    #expect(stroke.points.first?.hasSamePosition(as: stroke.points[4]) == true)
    #expect(stroke.bounds == StrokeBounds(minX: 10, minY: 10, maxX: 30, maxY: 20))
  }

  @Test func ellipseFillsItsBoundingBoxAndIsClosed() throws {
    let stroke = try #require(ShapeBuilder.stroke(.ellipse, from: point(0, 0), to: point(40, 20)))
    let bounds = try #require(stroke.bounds)
    #expect(abs(bounds.width - 40) < 1e-9)
    #expect(abs(bounds.height - 20) < 1e-9)
    let first = try #require(stroke.points.first)
    let last = try #require(stroke.points.last)
    #expect(abs(first.x - last.x) < 1e-9 && abs(first.y - last.y) < 1e-9)
  }

  @Test func arrowEndsWithAHeadAtTheEndPointOnly() throws {
    let arrow = try #require(ShapeBuilder.stroke(.arrow, from: point(0, 0), to: point(100, 0)))
    let double = try #require(
      ShapeBuilder.stroke(.doubleArrow, from: point(0, 0), to: point(100, 0)))
    #expect(arrow.points.count == 5)
    #expect(double.points.count == 8)
    // Barbs trail behind the tip, on both sides of the shaft.
    #expect(arrow.points[2].x < 100 && arrow.points[4].x < 100)
    #expect(arrow.points[2].y * arrow.points[4].y < 0)
    // The tail gets a head too: a barb lies ahead of the start point.
    #expect(double.points[0].x > 0)
  }

  @Test func axesMeetAtTheBottomLeftCorner() throws {
    let stroke = try #require(ShapeBuilder.stroke(.axes, from: point(10, 10), to: point(50, 40)))
    #expect(stroke.points.contains { $0.x == 10 && $0.y == 40 })
    #expect(stroke.points.contains { $0.x == 10 && $0.y == 10 })
    #expect(stroke.points.contains { $0.x == 50 && $0.y == 40 })
  }

  @Test func timesNeverDecrease() throws {
    let stroke = try #require(
      ShapeBuilder.stroke(.ellipse, from: point(0, 0, time: 0), to: point(9, 9, time: 2)))
    #expect(zip(stroke.points, stroke.points.dropFirst()).allSatisfy { $0.time <= $1.time })
    #expect(stroke.duration == 2)
  }

  @Test func splinePassesThroughItsControlPoints() throws {
    let controls = [point(0, 0), point(10, 20), point(30, 10), point(40, 40)]
    let stroke = try #require(ShapeBuilder.spline(through: controls))
    for control in controls {
      #expect(
        stroke.points.contains { abs($0.x - control.x) < 1e-9 && abs($0.y - control.y) < 1e-9 })
    }
    #expect(stroke.points.count == 1 + 3 * ShapeBuilder.splineSamplesPerSpan)
  }

  @Test func splineNeedsTwoDistinctPoints() {
    #expect(ShapeBuilder.spline(through: [point(1, 1), point(1, 1)]) == nil)
    #expect(ShapeBuilder.spline(through: []) == nil)
  }
}

struct ShapeRecognizerTests {
  /// A hand-drawn-looking stroke: the outline sampled every few points, with a deterministic
  /// wobble standing in for a recorded hand.
  private func drawn(_ outline: [(Double, Double)], wobble: Double = 1.5) -> Stroke {
    var points: [StrokePoint] = []
    for (index, vertex) in outline.enumerated() {
      let noise = wobble * sin(Double(index) * 2.3)
      points.append(
        StrokePoint(
          x: vertex.0 + noise, y: vertex.1 - noise * 0.7, time: Double(index) * 0.01))
    }
    return Stroke(points: points)
  }

  private func along(
    _ a: (Double, Double), _ b: (Double, Double), steps: Int = 20
  ) -> [(Double, Double)] {
    (0..<steps).map { i in
      let t = Double(i) / Double(steps)
      return (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
    }
  }

  @Test func wobblyLineBecomesALine() throws {
    let result = try #require(
      ShapeRecognizer.recognize(drawn(along((10, 10), (210, 60), steps: 40))))
    #expect(result.shape == .line)
    #expect(result.stroke.points.count == 2)
  }

  @Test func wobblyRectangleBecomesARectangle() throws {
    let outline =
      along((20, 20), (220, 20)) + along((220, 20), (220, 120))
      + along((220, 120), (20, 120)) + along((20, 120), (20, 22)) + [(21, 21)]
    let result = try #require(ShapeRecognizer.recognize(drawn(outline)))
    #expect(result.shape == .rectangle)
    #expect(result.stroke.points.count == 5)
  }

  @Test func wobblyCircleBecomesAnEllipse() throws {
    let outline = (0...60).map { i -> (Double, Double) in
      let angle = 2 * Double.pi * Double(i) / 60
      return (100 + 80 * cos(angle), 100 + 50 * sin(angle))
    }
    let result = try #require(ShapeRecognizer.recognize(drawn(outline)))
    #expect(result.shape == .ellipse)
  }

  @Test func keepsThePenOfTheOriginalStroke() throws {
    var stroke = drawn(along((0, 0), (100, 0)))
    stroke.pen.width = 7
    let result = try #require(ShapeRecognizer.recognize(stroke))
    #expect(result.stroke.pen.width == 7)
  }

  @Test func leavesScribblesAndTapsAlone() {
    let zigzag = (0..<40).map { i in (Double(i) * 5, i.isMultiple(of: 2) ? 0.0 : 60.0) }
    #expect(ShapeRecognizer.recognize(drawn(zigzag, wobble: 0)) == nil)
    #expect(ShapeRecognizer.recognize(drawn([(0, 0), (2, 2)], wobble: 0)) == nil)
    #expect(ShapeRecognizer.recognize(Stroke()) == nil)
  }

  @Test func leavesAnOpenCurveAlone() {
    let arc = (0...30).map { i -> (Double, Double) in
      let angle = Double.pi * Double(i) / 30
      return (100 + 80 * cos(angle), 100 + 80 * sin(angle))
    }
    #expect(ShapeRecognizer.recognize(drawn(arc, wobble: 0)) == nil)
  }
}

/// Strokes stored as JSON in `Resources/Strokes`, with the irregular timing, pressure and
/// drift of a hand rather than a clean formula. They can be replaced by captures from the
/// app's input view without changing the tests.
struct RecordedStrokeTests {
  private func recorded(_ name: String) throws -> Stroke {
    let url = try #require(
      Bundle.module.url(
        forResource: name, withExtension: "json", subdirectory: "Resources/Strokes"))
    return try JSONDecoder().decode(Stroke.self, from: Data(contentsOf: url))
  }

  @Test func recordedLineIsRecognized() throws {
    let result = try #require(ShapeRecognizer.recognize(recorded("line")))
    #expect(result.shape == .line)
  }

  @Test func recordedRectangleIsRecognized() throws {
    let result = try #require(ShapeRecognizer.recognize(recorded("rectangle")))
    #expect(result.shape == .rectangle)
    #expect(result.stroke.isPolyline)
  }

  @Test func recordedEllipseIsRecognized() throws {
    let result = try #require(ShapeRecognizer.recognize(recorded("ellipse")))
    #expect(result.shape == .ellipse)
  }

  @Test func recordedScribbleIsLeftAlone() throws {
    #expect(ShapeRecognizer.recognize(try recorded("scribble")) == nil)
  }

  @Test func oldFilesWithoutPolylineFlagDecodeAsFreehand() throws {
    let stroke = try recorded("line")
    #expect(!stroke.isPolyline)
  }
}

struct ShapeRenderingTests {
  private func render(_ stroke: Stroke) throws -> (width: Int, pixels: [UInt8]) {
    let image = try StrokeRendererTests.render([stroke])
    return (image.width, StrokeRendererTests.pixels(of: image))
  }

  /// Whether any pixel inside the box is clearly inked (the page is white).
  private func hasInk(
    _ page: (width: Int, pixels: [UInt8]), x: ClosedRange<Int>, y: ClosedRange<Int>
  ) -> Bool {
    let scale = 2
    for py in (y.lowerBound * scale)...(y.upperBound * scale) {
      for px in (x.lowerBound * scale)...(x.upperBound * scale)
      where page.pixels[(py * page.width + px) * 4] < 128 {
        return true
      }
    }
    return false
  }

  @Test func rectangleKeepsItsCornersSharp() throws {
    let stroke = try #require(
      ShapeBuilder.stroke(
        .rectangle, from: StrokePoint(x: 40, y: 30), to: StrokePoint(x: 140, y: 70),
        pen: Pen(width: 2)))
    let page = try render(stroke)
    #expect(hasInk(page, x: 139...141, y: 29...31), "corner is drawn")
    #expect(!hasInk(page, x: 145...199, y: 0...99), "nothing overshoots the right side")
    #expect(!hasInk(page, x: 0...199, y: 0...26), "nothing overshoots the top")
    #expect(!hasInk(page, x: 0...199, y: 74...99), "nothing overshoots the bottom")
    #expect(!hasInk(page, x: 60...120, y: 40...60), "the inside stays empty")
  }

  @Test func arrowStaysInsideItsVertices() throws {
    let stroke = try #require(
      ShapeBuilder.stroke(
        .arrow, from: StrokePoint(x: 20, y: 50), to: StrokePoint(x: 180, y: 50),
        pen: Pen(width: 2)))
    let page = try render(stroke)
    #expect(hasInk(page, x: 168...172, y: 44...46), "upper barb is straight and drawn")
    #expect(hasInk(page, x: 168...172, y: 54...56), "lower barb is straight and drawn")
    #expect(!hasInk(page, x: 184...199, y: 0...99), "nothing passes the tip")
    #expect(!hasInk(page, x: 0...199, y: 0...39), "barbs do not curve outward")
    #expect(!hasInk(page, x: 0...199, y: 61...99), "barbs do not curve outward")
  }
}

struct ShapeErasureTests {
  @Test func partiallyErasedRectangleStaysAPolyline() throws {
    let rectangle = try #require(
      ShapeBuilder.stroke(.rectangle, from: StrokePoint(x: 0, y: 0), to: StrokePoint(x: 100, y: 50))
    )
    let pieces = Eraser(mode: .partial, radius: 5).erase(
      [rectangle], from: (x: 100, y: 25), to: (x: 100, y: 25))
    #expect(pieces != [rectangle], "the eraser cut the rectangle")
    #expect(!pieces.isEmpty)
    #expect(pieces.allSatisfy { $0.isPolyline })
  }
}
