import Testing

@testable import KakimoKit

struct StrokePointTests {
  @Test func defaultsToFullPressureUprightAtTimeZero() {
    let point = StrokePoint(x: 3, y: 4)
    #expect(point.pressure == 1)
    #expect(point.tiltX == 0)
    #expect(point.tiltY == 0)
    #expect(point.time == 0)
  }

  @Test func clampsOutOfRangeValues() {
    let point = StrokePoint(x: 0, y: 0, pressure: 1.2, tiltX: -1.5, tiltY: 2, time: -0.1)
    #expect(point.pressure == 1)
    #expect(point.tiltX == -1)
    #expect(point.tiltY == 1)
    #expect(point.time == 0)

    #expect(StrokePoint(x: 0, y: 0, pressure: -0.3).pressure == 0)
  }

  @Test func replacesMissingValuesWithDefaults() {
    let point = StrokePoint(
      x: 0, y: 0, pressure: .nan, tiltX: .nan, tiltY: .nan, time: .nan)
    #expect(point.pressure == 1)
    #expect(point.tiltX == 0)
    #expect(point.tiltY == 0)
    #expect(point.time == 0)
  }

  @Test func keepsInRangeValues() {
    let point = StrokePoint(x: 10.5, y: -2, pressure: 0.42, tiltX: -0.3, tiltY: 0.7, time: 1.25)
    #expect(point.x == 10.5)
    #expect(point.y == -2)
    #expect(point.pressure == 0.42)
    #expect(point.tiltX == -0.3)
    #expect(point.tiltY == 0.7)
    #expect(point.time == 1.25)
  }

  @Test func comparesPositionOnly() {
    let point = StrokePoint(x: 1, y: 2, pressure: 0.2, time: 0)
    #expect(point.hasSamePosition(as: StrokePoint(x: 1, y: 2, pressure: 0.9, time: 3)))
    #expect(!point.hasSamePosition(as: StrokePoint(x: 1, y: 2.5)))
  }
}

struct StrokeTests {
  @Test func startsEmpty() {
    let stroke = Stroke()
    #expect(stroke.isEmpty)
    #expect(stroke.points.isEmpty)
    #expect(stroke.bounds == nil)
    #expect(stroke.duration == 0)
  }

  @Test func appendsPointsInOrder() {
    var stroke = Stroke()
    let points = [
      StrokePoint(x: 0, y: 0, pressure: 0.1, time: 0),
      StrokePoint(x: 1, y: 0, pressure: 0.5, time: 0.01),
      StrokePoint(x: 2, y: 1, pressure: 0.8, time: 0.02),
    ]
    for point in points {
      stroke.append(point)
    }
    #expect(!stroke.isEmpty)
    #expect(stroke.points == points)
  }

  @Test func initializerCleansUpLikeAppend() {
    let points = [
      StrokePoint(x: 0, y: 0, pressure: 0.1, time: 0),
      StrokePoint(x: 0, y: 0, pressure: 0.4, time: 0.01),
      StrokePoint(x: 5, y: 5, time: 0.02),
    ]
    var appended = Stroke()
    for point in points {
      appended.append(point)
    }
    #expect(Stroke(points: points) == appended)
    #expect(Stroke(points: points).points.count == 2)
  }

  @Test func foldsAPointAtTheSamePositionIntoTheLastOne() {
    var stroke = Stroke()
    stroke.append(StrokePoint(x: 4, y: 4, pressure: 0.1, tiltX: 0, tiltY: 0, time: 0))
    stroke.append(StrokePoint(x: 4, y: 4, pressure: 0.6, tiltX: 0.2, tiltY: -0.4, time: 0.05))

    #expect(stroke.points.count == 1)
    let point = stroke.points[0]
    #expect(point.pressure == 0.6)
    #expect(point.tiltX == 0.2)
    #expect(point.tiltY == -0.4)
    // The point keeps the time it was first reached.
    #expect(point.time == 0)
  }

  @Test func keepsTimesNonDecreasing() {
    var stroke = Stroke()
    stroke.append(StrokePoint(x: 0, y: 0, time: 0.2))
    stroke.append(StrokePoint(x: 1, y: 0, time: 0.1))
    stroke.append(StrokePoint(x: 2, y: 0, time: 0.3))

    #expect(stroke.points.map(\.time) == [0.2, 0.2, 0.3])
  }

  @Test func measuresDurationFromFirstToLastPoint() {
    let stroke = Stroke(points: [
      StrokePoint(x: 0, y: 0, time: 0.5),
      StrokePoint(x: 1, y: 1, time: 0.75),
      StrokePoint(x: 2, y: 2, time: 1.5),
    ])
    #expect(stroke.duration == 1)
  }

  @Test func boundsEncloseEveryPoint() {
    let stroke = Stroke(points: [
      StrokePoint(x: 10, y: 20),
      StrokePoint(x: -5, y: 40),
      StrokePoint(x: 30, y: 15),
    ])
    let bounds = StrokeBounds(minX: -5, minY: 15, maxX: 30, maxY: 40)
    #expect(stroke.bounds == bounds)
    #expect(bounds.width == 35)
    #expect(bounds.height == 25)
  }

  @Test func singlePointStrokeHasEmptyBounds() {
    let stroke = Stroke(points: [StrokePoint(x: 7, y: 8)])
    #expect(stroke.bounds == StrokeBounds(minX: 7, minY: 8, maxX: 7, maxY: 8))
    #expect(stroke.bounds?.width == 0)
    #expect(stroke.duration == 0)
  }
}
