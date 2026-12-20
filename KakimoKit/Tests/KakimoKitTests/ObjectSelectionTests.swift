import CoreGraphics
import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct ObjectSelectionTests {
  private func rectangle(_ x: Double, _ y: Double, _ w: Double, _ h: Double, fill: Double = 0)
    -> Stroke
  {
    var pen = Pen.standard
    pen.fill = fill
    let x2 = x + w
    let y2 = y + h
    return Stroke(
      points: [(x, y), (x2, y), (x2, y2), (x, y2), (x, y)].enumerated().map {
        StrokePoint(x: $1.0, y: $1.1, time: Double($0))
      }, pen: pen, isPolyline: true)
  }

  private func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Stroke {
    Stroke(points: [StrokePoint(x: x1, y: y1), StrokePoint(x: x2, y: y2, time: 1)])
  }

  private func makePage(strokes: [Stroke] = []) -> (Page, UndoManager) {
    let manager = UndoManager()
    manager.groupsByEvent = false
    return (Page(strokes: strokes, undoManager: manager), manager)
  }

  private func undoable(_ manager: UndoManager, _ body: () -> Void) {
    manager.beginUndoGrouping()
    body()
    manager.endUndoGrouping()
  }

  // MARK: Hit testing

  @Test func clickInsideAClosedShapeHitsIt() {
    let (page, _) = makePage(strokes: [rectangle(100, 100, 200, 100)])
    let hit = page.hit(atX: 200, y: 150, tolerance: 7)
    #expect(hit == .stroke(StrokeReference(layerID: page.activeLayerID, index: 0)))
    #expect(page.hit(atX: 400, y: 150, tolerance: 7) == nil)
  }

  @Test func toleranceReachesThinInkFromAFewPointsAway() {
    let (page, _) = makePage(strokes: [line(0, 50, 100, 50)])
    #expect(page.hit(atX: 50, y: 56, tolerance: 7) != nil)
    #expect(page.hit(atX: 50, y: 60, tolerance: 7) == nil)
  }

  @Test func inkInsideAnUnfilledShapeWinsOverItsInterior() {
    // The line is drawn first, under the rectangle, yet a click on it picks it.
    let (page, _) = makePage(strokes: [line(150, 150, 250, 150), rectangle(100, 100, 200, 100)])
    let layer = page.activeLayerID
    #expect(
      page.hit(atX: 200, y: 151, tolerance: 2) == .stroke(StrokeReference(layerID: layer, index: 0))
    )
    #expect(
      page.hit(atX: 200, y: 180, tolerance: 2) == .stroke(StrokeReference(layerID: layer, index: 1))
    )
  }

  @Test func aFilledShapeOnTopHidesWhatIsUnder() {
    let (page, _) = makePage(strokes: [
      line(150, 150, 250, 150), rectangle(100, 100, 200, 100, fill: 1),
    ])
    #expect(
      page.hit(atX: 200, y: 151, tolerance: 2)
        == .stroke(StrokeReference(layerID: page.activeLayerID, index: 1)))
  }

  @Test func textBoxesAreOnTopAndPicturesUnderTheInk() {
    let (page, manager) = makePage(strokes: [line(0, 20, 300, 20)])
    let image = PageImage(attachment: "a.png", rect: CGRect(x: 0, y: 0, width: 300, height: 100))
    let box = TextBox(text: "Hi", x: 10, y: 15)
    undoable(manager) { _ = page.add(image) }
    #expect(page.hit(atX: 150, y: 60, tolerance: 7) == .object(.image(image.id)))
    #expect(
      page.hit(atX: 150, y: 20, tolerance: 7)
        == .stroke(StrokeReference(layerID: page.activeLayerID, index: 0)))
    undoable(manager) { _ = page.add(box) }
    #expect(page.hit(atX: 15, y: 20, tolerance: 7) == .object(.textBox(box.id)))
  }

  @Test func handDrawnLoopCountsAsClosedButAnOpenLineDoesNot() {
    let loop = Stroke(
      points: (0...20).map { i in
        let a = Double(i) / 20 * 2 * .pi * 0.97
        return StrokePoint(x: 100 + 50 * cos(a), y: 100 + 50 * sin(a), time: Double(i))
      })
    #expect(HitTesting.isClosed(loop))
    #expect(!HitTesting.isClosed(line(0, 0, 100, 100)))
  }

  @Test func rectangleAndLassoPickObjects() {
    let a = PageObject.image(UUID())
    let b = PageObject.formula(UUID())
    let objects: [(object: PageObject, frame: CGRect)] = [
      (a, CGRect(x: 0, y: 0, width: 10, height: 10)),
      (b, CGRect(x: 100, y: 100, width: 10, height: 10)),
    ]
    let touched = HitTesting.objects(
      in: StrokeBounds(minX: 5, minY: 5, maxX: 50, maxY: 50), of: objects)
    #expect(touched == [a])
    let lasso: [(x: Double, y: Double)] = [(90, 90), (120, 90), (120, 120), (90, 120)]
    #expect(HitTesting.objects(inLasso: lasso, of: objects) == [b])
  }

  // MARK: Select all, delete, cut, paste

  @Test func selectAllTakesVisibleStrokesAndEveryObject() {
    let (page, manager) = makePage(strokes: [line(0, 0, 10, 10), line(0, 20, 10, 30)])
    var hidden: Layer!
    undoable(manager) { hidden = page.addLayer() }
    undoable(manager) { _ = page.add(line(50, 50, 60, 60)) }
    undoable(manager) { _ = page.setLayerVisible(false, for: hidden.id) }
    let box = TextBox(text: "A", x: 0, y: 0)
    undoable(manager) { _ = page.add(box) }
    page.selectAll()
    #expect(page.selection.count == 2)
    #expect(page.selectedObjects == [.textBox(box.id)])
    #expect(page.hasSelection)
    page.clearSelection()
    #expect(!page.hasSelection)
  }

  @Test func deleteRemovesStrokesAndObjectsAsOneUndoStep() {
    let (page, manager) = makePage(strokes: [line(0, 0, 10, 10), line(0, 20, 10, 30)])
    let image = PageImage(attachment: "a.png", rect: CGRect(x: 0, y: 0, width: 5, height: 5))
    let formula = PageFormula(
      source: "x", rect: CGRect(x: 0, y: 0, width: 5, height: 5), attachment: "f.pdf")
    let box = TextBox(text: "A", x: 0, y: 0)
    undoable(manager) { _ = page.add(image) }
    undoable(manager) { _ = page.add(formula) }
    undoable(manager) { _ = page.add(box) }
    page.select(
      [StrokeReference(layerID: page.activeLayerID, index: 1)],
      objects: [.image(image.id), .formula(formula.id), .textBox(box.id)])
    undoable(manager) { #expect(page.deleteSelection()) }
    #expect(page.strokes.count == 1)
    #expect(page.images.isEmpty && page.formulas.isEmpty && page.textBoxes.isEmpty)
    #expect(!page.hasSelection)
    #expect(manager.undoActionName == "Delete")
    manager.undo()
    #expect(page.strokes.count == 2)
    #expect(page.images == [image] && page.formulas == [formula] && page.textBoxes == [box])
    manager.redo()
    #expect(page.strokes.count == 1 && page.images.isEmpty)
    #expect(!page.deleteSelection())
  }

  @Test func cutThenPasteRestoresInPlace() throws {
    let (page, manager) = makePage(strokes: [line(0, 0, 10, 10)])
    let box = TextBox(text: "A", x: 40, y: 40)
    undoable(manager) { _ = page.add(box) }
    page.selectAll()
    var clipboard: StrokeClipboard?
    undoable(manager) { clipboard = page.cutSelection() }
    let cut = try #require(clipboard)
    #expect(page.strokes.isEmpty && page.textBoxes.isEmpty)
    #expect(manager.undoActionName == "Cut")
    // The originals are gone, so the paste lands where they were.
    let offset = page.pasteOffset(for: cut)
    #expect(offset.dx == 0 && offset.dy == 0)
    undoable(manager) { page.paste(cut, dx: offset.dx, dy: offset.dy) }
    #expect(page.strokes == cut.strokes)
    #expect(page.textBoxes.map(\.text) == ["A"])
    #expect(page.textBoxes[0].id != box.id)
    #expect(page.selection.count == 1 && page.selectedObjects.count == 1)
    manager.undo()
    #expect(page.strokes.isEmpty && page.textBoxes.isEmpty)
  }

  @Test func pasteNextToAStillPresentOriginalStepsAside() throws {
    let (page, manager) = makePage(strokes: [line(10, 10, 20, 20)])
    page.selectAll()
    let copy = try #require(page.copySelection())
    let first = page.pasteOffset(for: copy)
    #expect(first.dx == 12 && first.dy == 12)
    undoable(manager) { page.paste(copy, dx: first.dx, dy: first.dy) }
    let second = page.pasteOffset(for: copy)
    #expect(second.dx == 24 && second.dy == 24)
  }

  @Test func pasteStaysOnThePage() {
    let (page, _) = makePage()
    let clipboard = StrokeClipboard(strokes: [line(-50, -50, -40, -40)])
    let offset = page.pasteOffset(for: clipboard)
    #expect(offset.dx == 50 && offset.dy == 50)
  }

  @Test func movingASelectionMovesObjectsInOneStep() {
    let (page, manager) = makePage(strokes: [line(0, 0, 10, 10)])
    let image = PageImage(attachment: "a.png", rect: CGRect(x: 100, y: 100, width: 20, height: 10))
    undoable(manager) { _ = page.add(image) }
    page.selectAll()
    undoable(manager) { #expect(page.moveSelection(dx: 5, dy: 7)) }
    #expect(page.images[0].rect.origin == CGPoint(x: 105, y: 107))
    #expect(page.strokes[0].points[0].x == 5)
    #expect(page.selection.count == 1 && page.selectedObjects.count == 1)
    manager.undo()
    #expect(page.images[0].rect.origin == CGPoint(x: 100, y: 100))
    // Undo selects again what was selected before the move: strokes and objects together.
    #expect(page.selection.count == 1 && page.selectedObjects.count == 1)
  }

  @Test func selectionBoundsCoverObjects() throws {
    let (page, manager) = makePage()
    let image = PageImage(attachment: "a.png", rect: CGRect(x: 10, y: 20, width: 30, height: 40))
    undoable(manager) { _ = page.add(image) }
    page.select([], objects: [.image(image.id), .textBox(UUID())])
    #expect(page.selectedObjects == [.image(image.id)])
    let box = try #require(page.selectionBounds)
    #expect(box == StrokeBounds(minX: 10, minY: 20, maxX: 40, maxY: 60))
  }

  @Test func clipboardRoundTripsThroughJSONWithAttachments() throws {
    let document = Document(pages: [Page()])
    let page = document.pages[0]
    let png = Data([0x89, 0x50, 0x4E, 0x47])
    document.attachments["a.png"] = png
    page.add(PageImage(attachment: "a.png", rect: CGRect(x: 0, y: 0, width: 5, height: 5)))
    page.selectAll()
    let clipboard = try #require(document.clipboard(of: page))
    #expect(clipboard.attachments == ["a.png": png])
    let decoded = try JSONDecoder().decode(
      StrokeClipboard.self, from: JSONEncoder().encode(clipboard))
    #expect(decoded == clipboard)
    let other = Document(pages: [Page()])
    other.paste(decoded, on: other.pages[0])
    #expect(other.attachments["a.png"] == png)
    #expect(other.pages[0].images.count == 1)
  }
}
