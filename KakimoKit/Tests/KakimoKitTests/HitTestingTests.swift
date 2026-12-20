import Testing

@testable import KakimoKit

@MainActor
struct HitTestingTests {
  private func line(
    _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, width: Double = 2
  ) -> Stroke {
    var pen = Pen.standard
    pen.width = width
    return Stroke(
      points: [StrokePoint(x: x1, y: y1), StrokePoint(x: x2, y: y2, time: 1)], pen: pen)
  }

  private func ref(_ layer: Layer, _ index: Int) -> StrokeReference {
    StrokeReference(layerID: layer.id, index: index)
  }

  @Test func tapHitsWithinHalfWidthPlusTolerance() {
    let layer = Layer(strokes: [line(0, 0, 100, 0, width: 4)])
    #expect(HitTesting.stroke(atX: 50, y: 2, tolerance: 0, in: [layer]) == ref(layer, 0))
    #expect(HitTesting.stroke(atX: 50, y: 5, tolerance: 0, in: [layer]) == nil)
    #expect(HitTesting.stroke(atX: 50, y: 5, tolerance: 4, in: [layer]) == ref(layer, 0))
    #expect(HitTesting.stroke(atX: 110, y: 0, tolerance: 4, in: [layer]) == nil)
  }

  @Test func tapPicksTheTopmostStrokeAcrossLayers() {
    let lower = Layer(strokes: [line(0, 0, 100, 0)])
    let upper = Layer(strokes: [line(0, 0, 100, 0), line(0, 0, 100, 0)])
    #expect(HitTesting.stroke(atX: 50, y: 0, tolerance: 1, in: [lower, upper]) == ref(upper, 1))
    #expect(HitTesting.stroke(atX: 50, y: 0, tolerance: 1, in: [upper, lower]) == ref(lower, 0))
  }

  @Test func hiddenLayersAreNeverHit() {
    var hidden = Layer(strokes: [line(0, 0, 100, 0)])
    hidden.isVisible = false
    let visible = Layer(strokes: [line(0, 50, 100, 50)])
    #expect(HitTesting.stroke(atX: 50, y: 0, tolerance: 5, in: [hidden, visible]) == nil)
    let box = StrokeBounds(minX: -10, minY: -10, maxX: 110, maxY: 60)
    #expect(HitTesting.strokes(in: box, of: [hidden, visible]) == [ref(visible, 0)])
    let lasso = [(-10.0, -10.0), (110, -10), (110, 60), (-10, 60)]
    #expect(HitTesting.strokes(inLasso: lasso, of: [hidden, visible]) == [ref(visible, 0)])
  }

  @Test func rectangleSelectsStrokesItTouches() {
    let layer = Layer(strokes: [
      line(0, 0, 100, 100),  // crosses the rectangle without a point inside
      line(200, 200, 300, 300),  // far away
      line(40, 40, 45, 45),  // inside
    ])
    let box = StrokeBounds(minX: 40, minY: 0, maxX: 60, maxY: 100)
    #expect(HitTesting.strokes(in: box, of: [layer]) == [ref(layer, 0), ref(layer, 2)])
  }

  @Test func rectangleSelectsAcrossLayers() {
    let a = Layer(strokes: [line(10, 10, 20, 20)])
    let b = Layer(strokes: [line(10, 10, 20, 20)])
    let box = StrokeBounds(minX: 0, minY: 0, maxX: 30, maxY: 30)
    #expect(HitTesting.strokes(in: box, of: [a, b]) == [ref(a, 0), ref(b, 0)])
  }

  @Test func lassoSelectsOnlyStrokesFullyInside() {
    let layer = Layer(strokes: [line(10, 10, 20, 20), line(10, 10, 90, 20)])
    let triangle = [(0.0, 0.0), (50, 0), (0, 50)]
    #expect(HitTesting.strokes(inLasso: triangle, of: [layer]) == [ref(layer, 0)])
  }

  @Test func lassoOfFewerThanThreeCornersSelectsNothing() {
    let layer = Layer(strokes: [line(10, 10, 20, 20)])
    #expect(HitTesting.strokes(inLasso: [(0, 0), (50, 50)], of: [layer]).isEmpty)
  }

  @Test func lassoHandlesConcaveOutlines() {
    let layer = Layer(strokes: [line(5, 45, 6, 46)])
    // A "U" opening upward: the notch (10...40, 0...40) is outside.
    let u = [(0.0, 0.0), (10, 0), (10, 40), (40, 40), (40, 0), (50, 0), (50, 50), (0, 50)]
    #expect(HitTesting.strokes(inLasso: u, of: [layer]) == [ref(layer, 0)])
    let notch = Layer(strokes: [line(20, 10, 30, 20)])
    #expect(HitTesting.strokes(inLasso: u, of: [notch]).isEmpty)
  }

  @Test func singlePointStrokeCanBeTappedAndSelected() {
    let layer = Layer(strokes: [Stroke(points: [StrokePoint(x: 10, y: 10)])])
    #expect(HitTesting.stroke(atX: 11, y: 10, tolerance: 2, in: [layer]) == ref(layer, 0))
    let box = StrokeBounds(minX: 0, minY: 0, maxX: 20, maxY: 20)
    #expect(HitTesting.strokes(in: box, of: [layer]) == [ref(layer, 0)])
  }

  @Test func boundsCoverSelectedStrokesWithTheirWidth() throws {
    let a = Layer(strokes: [line(0, 0, 10, 10, width: 4), line(500, 500, 600, 600)])
    let b = Layer(strokes: [line(20, 30, 40, 50, width: 2)])
    let box = try #require(HitTesting.bounds(of: [ref(a, 0), ref(b, 0)], in: [a, b]))
    #expect(box == StrokeBounds(minX: -2, minY: -2, maxX: 41, maxY: 51))
    #expect(HitTesting.bounds(of: [], in: [a, b]) == nil)
  }

  @Test func pageSelectsOnAnyLayerAndClearsOnEdit() {
    let page = Page(layers: [
      Layer(strokes: [line(0, 0, 10, 10)]), Layer(strokes: [line(0, 0, 10, 10)]),
    ])
    let all = HitTesting.strokes(
      in: StrokeBounds(minX: 0, minY: 0, maxX: 20, maxY: 20), of: page.layers)
    page.select(all)
    #expect(page.selection.count == 2)
    #expect(page.selectedStrokes.count == 2)
    page.add(line(0, 0, 1, 1))
    #expect(page.selection.isEmpty)
  }

  @Test func pageSelectionCanExtendAndDropsInvalidReferences() {
    let page = Page(layers: [Layer(strokes: [line(0, 0, 10, 10), line(0, 0, 10, 10)])])
    let layer = page.layers[0]
    page.select([ref(layer, 0)])
    page.select([ref(layer, 1), ref(layer, 7)], extending: true)
    #expect(page.selection == [ref(layer, 0), ref(layer, 1)])
    page.select([ref(layer, 1)])
    #expect(page.selection == [ref(layer, 1)])
    page.clearSelection()
    #expect(page.selection.isEmpty)
  }
}
