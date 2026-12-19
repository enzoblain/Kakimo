import Testing

@testable import KakimoKit

struct EraserTests {
  /// A horizontal stroke from x = 0 to 100 at y = 0, with a point every 10 points.
  private func line(pressureAtEnd: Double = 1) -> Stroke {
    Stroke(
      points: (0...10).map {
        StrokePoint(
          x: Double($0) * 10, y: 0, pressure: $0 == 10 ? pressureAtEnd : 1, time: Double($0))
      })
  }

  private func tap(_ eraser: Eraser, _ strokes: [Stroke], x: Double, y: Double) -> [Stroke] {
    eraser.erase(strokes, from: (x, y), to: (x, y))
  }

  @Test func partialEraserSplitsAStrokeInTwo() throws {
    let result = tap(Eraser(mode: .partial, radius: 5), [line()], x: 50, y: 0)
    #expect(result.count == 2)
    #expect(result[0].points.last?.x == 45)
    #expect(result[1].points.first?.x == 55)
    #expect(result[0].points.first?.x == 0)
    #expect(result[1].points.last?.x == 100)
  }

  @Test func cutPointsInterpolatePressureAndTime() throws {
    let result = tap(Eraser(radius: 5), [line(pressureAtEnd: 0)], x: 95, y: 0)
    let kept = try #require(result.first?.points.last)
    #expect(kept.x == 90)
    #expect(result.count == 1)

    let cut = tap(Eraser(radius: 5), [line(pressureAtEnd: 0)], x: 100, y: 0)
    let end = try #require(cut.first?.points.last)
    #expect(end.x == 95)
    #expect(abs(end.pressure - 0.5) < 1e-9)
    #expect(abs(end.time - 9.5) < 1e-9)
  }

  @Test func partialEraserTrimsTheEndsOfAStroke() {
    let eraser = Eraser(radius: 15)
    let head = tap(eraser, [line()], x: 0, y: 0)
    #expect(head.count == 1)
    #expect(head[0].points.first?.x == 15)

    let tail = tap(eraser, [line()], x: 100, y: 0)
    #expect(tail.count == 1)
    #expect(tail[0].points.last?.x == 85)
  }

  @Test func partialEraserCutsBetweenPointsWithoutAPointInside() {
    let sparse = Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 100, y: 0)])
    let result = tap(Eraser(radius: 2), [sparse], x: 50, y: 1)
    #expect(result.count == 2)
    #expect(result[0].points.last?.x ?? 0 < 50)
    #expect(result[1].points.first?.x ?? 0 > 50)
  }

  @Test func partialEraserRemovesAStrokeEntirelyCovered() {
    let short = Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 4, y: 0)])
    #expect(tap(Eraser(radius: 10), [short], x: 2, y: 0).isEmpty)
  }

  @Test func eraserLeavesDistantStrokesUntouched() {
    let strokes = [line()]
    #expect(tap(Eraser(mode: .partial, radius: 5), strokes, x: 50, y: 20) == strokes)
    #expect(tap(Eraser(mode: .stroke, radius: 5), strokes, x: 50, y: 20) == strokes)
  }

  @Test func wholeStrokeEraserRemovesOnlyTheTouchedStroke() {
    let other = Stroke(points: [StrokePoint(x: 0, y: 50), StrokePoint(x: 100, y: 50)])
    let result = tap(Eraser(mode: .stroke, radius: 3), [line(), other], x: 20, y: 2)
    #expect(result == [other])
  }

  @Test func wholeStrokeEraserTouchesBetweenPoints() {
    let sparse = Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 100, y: 0)])
    #expect(tap(Eraser(mode: .stroke, radius: 1), [sparse], x: 50, y: 0).isEmpty)
  }

  @Test func sweepingMoveCrossesAStrokeBetweenEvents() {
    let wall = Stroke(points: [StrokePoint(x: 50, y: -20), StrokePoint(x: 50, y: 20)])
    let sweep = { (mode: Eraser.Mode) in
      Eraser(mode: mode, radius: 2).erase([wall], from: (0, 0), to: (100, 0))
    }
    #expect(sweep(.stroke).isEmpty)
    let pieces = sweep(.partial)
    #expect(pieces.count == 2)
    #expect(pieces[0].points.last?.y == -2)
    #expect(pieces[1].points.first?.y == 2)
  }

  @Test func sweepingMoveIgnoresStrokesBesideIt() {
    let wall = Stroke(points: [StrokePoint(x: 50, y: 10), StrokePoint(x: 50, y: 30)])
    let result = Eraser(radius: 2).erase([wall], from: (0, 0), to: (100, 0))
    #expect(result == [wall])
  }

  @Test func erasingKeepsStrokeOrderAndSplitsInPlace() {
    let first = Stroke(points: [StrokePoint(x: 0, y: 80), StrokePoint(x: 10, y: 80)])
    let last = Stroke(points: [StrokePoint(x: 0, y: 90), StrokePoint(x: 10, y: 90)])
    let result = tap(Eraser(radius: 5), [first, line(), last], x: 50, y: 0)
    #expect(result.count == 4)
    #expect(result.first == first)
    #expect(result.last == last)
  }

  @Test func singlePointStrokeIsRemovedOnlyWhenTouched() {
    let dot = Stroke(points: [StrokePoint(x: 10, y: 10)])
    #expect(tap(Eraser(radius: 3), [dot], x: 12, y: 10).isEmpty)
    #expect(tap(Eraser(radius: 3), [dot], x: 20, y: 10) == [dot])
  }

  @Test func zeroRadiusEraserOnlyHitsExactlyOnTheStroke() {
    let result = tap(Eraser(radius: 0), [line()], x: 50, y: 0)
    #expect(result.count == 2)
    #expect(tap(Eraser(radius: 0), [line()], x: 50, y: 1) == [line()])
  }

  @Test func negativeRadiusBecomesZero() {
    #expect(Eraser(radius: -3).radius == 0)
  }
}
