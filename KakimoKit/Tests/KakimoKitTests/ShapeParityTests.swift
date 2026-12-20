import Foundation
import Testing

@testable import KakimoKit

/// The Xournal++ behaviours of the shape tools, the recognizer, the geometry instruments and
/// the vertical space tool (task 9.3).
@MainActor
struct ShapeParityTests {
  private func point(_ x: Double, _ y: Double) -> StrokePoint { StrokePoint(x: x, y: y) }

  private func line(_ a: (Double, Double), _ b: (Double, Double), steps: Int = 30) -> Stroke {
    Stroke(
      points: (0...steps).map { step in
        let t = Double(step) / Double(steps)
        return StrokePoint(
          x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t, time: Double(step) / 100)
      })
  }

  private func polyline(_ corners: [(Double, Double)]) -> Stroke {
    var points: [StrokePoint] = []
    for (a, b) in zip(corners, corners.dropFirst()) {
      points += line(a, b, steps: 20).points.dropLast()
    }
    if let last = corners.last { points.append(point(last.0, last.1)) }
    return Stroke(points: points)
  }

  // MARK: Shape modifiers

  @Test func shiftKeepsASquareTowardsThePointer() {
    let frame = ShapeBuilder.frame(
      from: point(10, 10), to: point(40, -50), square: true, fromCenter: false)
    #expect(frame.end.x == 70)
    #expect(frame.end.y == -50)
  }

  @Test func optionDrawsFromTheCenter() {
    let frame = ShapeBuilder.frame(
      from: point(100, 100), to: point(130, 120), square: false, fromCenter: true)
    #expect(frame.start.x == 70 && frame.start.y == 80)
    #expect(frame.end.x == 130 && frame.end.y == 120)
  }

  // MARK: Spline

  @Test func knotsWithoutTangentsGiveTheSmoothCurve() throws {
    let points = [point(0, 0), point(50, 40), point(100, 0)]
    let smooth = try #require(ShapeBuilder.spline(through: points))
    let knots = try #require(ShapeBuilder.spline(knots: points.map { SplineKnot(point: $0) }))
    #expect(smooth.points.count == knots.points.count)
  }

  @Test func aTangentBendsTheCurve() throws {
    let straight = try #require(
      ShapeBuilder.spline(knots: [SplineKnot(point: point(0, 0)), SplineKnot(point: point(90, 0))]))
    let bent = try #require(
      ShapeBuilder.spline(knots: [
        SplineKnot(point: point(0, 0), tangent: (0, 60)), SplineKnot(point: point(90, 0)),
      ]))
    #expect(straight.points.allSatisfy { abs($0.y) < 1e-9 })
    #expect(bent.points.contains { $0.y > 10 })
    #expect(bent.points.last?.x == 90)
  }

  @Test func knotKeysTurnAndScaleTheTangent() throws {
    let knot = SplineKnot(point: point(0, 0), tangent: (10, 0))
    let turned = try #require(knot.turned(by: .pi / 2).tangent)
    #expect(abs(turned.x) < 1e-9 && abs(turned.y - 10) < 1e-9)
    #expect(knot.scaled(by: 2).tangent?.x == 20)
    #expect(SplineKnot(point: point(0, 0)).turned(by: 1).tangent == nil)
    #expect(knot.moved(byX: 3, y: -2).point.x == 3)
  }

  // MARK: Snapping

  @Test func gridToleranceLeavesFarPointsAlone() {
    let near = Snapping.snapToGrid(point(13, 29), spacing: 14, tolerance: 0.5)
    #expect(near.x == 14 && near.y == 28)
    let far = Snapping.snapToGrid(point(18, 21), spacing: 14, tolerance: 0.5)
    #expect(far.x == 18 && far.y == 21)
  }

  @Test func rotationToleranceLeavesFarAnglesAlone() {
    let step = Snapping.angleStep
    #expect(Snapping.snapAngle(step + 0.01, tolerance: 0.3) == step)
    #expect(Snapping.snapAngle(step * 1.4, tolerance: 0.3) == step * 1.4)
  }

  // MARK: Recognizer

  @Test func recognizesATriangle() throws {
    let result = try #require(
      ShapeRecognizer.recognize(polyline([(0, 100), (60, 0), (120, 100), (0, 100)])))
    #expect(result.shape == .triangle)
    #expect(result.stroke.points.count == 4)
  }

  @Test func snapsANearlyHorizontalLine() throws {
    let result = try #require(ShapeRecognizer.recognize(line((10, 50), (210, 57))))
    #expect(result.shape == .line)
    #expect(result.stroke.points.map(\.y) == [50, 50])
  }

  @Test func snapsRecognizedShapesToTheGrid() throws {
    let result = try #require(
      ShapeRecognizer.recognize(line((13, 15), (99, 70)), gridSpacing: 14))
    #expect(result.stroke.points.allSatisfy { $0.x.truncatingRemainder(dividingBy: 14) == 0 })
  }

  @Test func joinsSuccessiveLinesIntoATriangle() throws {
    let first = try #require(ShapeRecognizer.recognize(line((0, 100), (60, 0)))).stroke
    let second = try #require(ShapeRecognizer.recognize(line((62, 2), (120, 100)))).stroke
    let result = try #require(
      ShapeRecognizer.recognize(line((118, 101), (2, 99)), after: [first, second]))
    #expect(result.shape == .triangle)
    #expect(result.replacing == 2)
  }

  @Test func joinsALineAndAHeadIntoAnArrow() throws {
    let shaft = try #require(ShapeRecognizer.recognize(line((0, 50), (200, 50)))).stroke
    let head = polyline([(185, 40), (200, 50), (185, 62)])
    let result = try #require(ShapeRecognizer.recognize(head, after: [shaft]))
    #expect(result.shape == .arrow)
    #expect(result.replacing == 1)
  }

  @Test func aLoneLineReplacesNothing() throws {
    let result = try #require(
      ShapeRecognizer.recognize(line((0, 0), (100, 100)), after: []))
    #expect(result.shape == .line)
    #expect(result.replacing == 0)
  }

  @Test func replacingStrokesIsOneUndoStep() {
    let undo = UndoManager()
    let old = line((0, 0), (10, 10))
    let page = Page(strokes: [old])
    page.undoManager = undo
    page.add(line((0, 0), (20, 20)), replacing: [old])
    #expect(page.strokes.count == 1)
    undo.undo()
    #expect(page.strokes == [old])
  }

  // MARK: Set square and compass

  @Test func setSquareScalesWithinItsRange() {
    let square = SetSquare(origin: (0, 0), legLength: 100)
    #expect(square.scaled(by: 2).legLength == 200)
    #expect(square.scaled(by: 0.01).legLength == SetSquare.legRange.lowerBound)
  }

  @Test func setSquareMovesAlongItsOwnAxes() {
    let square = SetSquare(origin: (0, 0), angle: .pi / 2).moved(along: 10, across: 0)
    #expect(abs(square.origin.x) < 1e-9 && abs(square.origin.y - 10) < 1e-9)
  }

  @Test func setSquareHasMillimetreAndDegreeMarks() {
    let marks = SetSquare(origin: (0, 0), legLength: 100).marks
    // 33 whole millimetres fit on each leg of a 100 pt square, and 35 degree marks.
    #expect(marks.count == 2 * 33 + 35)
    let square = SetSquare(origin: (0, 0), legLength: 100)
    #expect(marks.allSatisfy { square.contains($0.end) || square.contains($0.start) })
  }

  @Test func compassDrawsAlongARadius() throws {
    let compass = Compass(center: (0, 0), radius: 100)
    let stroke = try #require(compass.radialStroke(from: point(30, 0), to: point(80, 25)))
    #expect(stroke.points.first?.x == 30)
    #expect(abs((stroke.points.last?.x ?? 0) - 80) < 1e-9)
    #expect(stroke.points.allSatisfy { abs($0.y) < 1e-9 })
  }

  // MARK: Vertical space

  @Test func draggingUpRemovesSpace() {
    let document = Document(pages: [
      Page(strokes: [line((0, 10), (10, 10)), line((0, 200), (10, 200))])
    ])
    #expect(document.insertSpace(at: 100, amount: -50, onPage: 0))
    #expect(document.pages[0].strokes.map { $0.bounds?.minY } == [10, 150])
  }

  @Test func reversedMovesWhatIsAbove() {
    let document = Document(pages: [
      Page(strokes: [line((0, 50), (10, 50)), line((0, 200), (10, 200))])
    ])
    #expect(document.insertSpace(at: 100, amount: -30, onPage: 0, above: true))
    #expect(document.pages[0].strokes.map { $0.bounds?.minY } == [20, 200])
  }

  @Test func movesOnlyTheActiveLayerAndEveryObject() {
    let page = Page(strokes: [line((0, 200), (10, 200))])
    page.add(TextBox(x: 0, y: 300))
    let other = page.addLayer()
    page.add(line((0, 220), (10, 220)))
    #expect(page.activeLayerID == other.id)
    let document = Document(pages: [page])
    #expect(document.insertSpace(at: 100, amount: 40, onPage: 0))
    #expect(page.layers[0].strokes.first?.bounds?.minY == 200)
    #expect(page.layers[1].strokes.first?.bounds?.minY == 260)
    #expect(page.textBoxes.first?.y == 340)
  }
}
