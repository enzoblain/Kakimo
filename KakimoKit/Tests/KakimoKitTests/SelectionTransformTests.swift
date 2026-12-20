import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct SelectionTransformTests {
  private func stroke(_ x: Double, _ y: Double) -> Stroke {
    Stroke(points: [StrokePoint(x: x, y: y), StrokePoint(x: x + 10, y: y, time: 1)])
  }

  private func makePage() -> (Page, UndoManager) {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let page = Page(
      strokes: [stroke(0, 0), stroke(0, 20), stroke(0, 40)], undoManager: manager)
    return (page, manager)
  }

  private func selecting(_ indices: [Int], in page: Page) {
    page.select(Set(indices.map { StrokeReference(layerID: page.activeLayerID, index: $0) }))
  }

  /// Runs an operation in its own undo group.
  private func undoable(_ manager: UndoManager, _ body: () -> Void) {
    manager.beginUndoGrouping()
    body()
    manager.endUndoGrouping()
  }

  @Test func moveUndoRedo() {
    let (page, manager) = makePage()
    let original = page.strokes
    selecting([0], in: page)
    undoable(manager) { page.moveSelection(dx: 5, dy: 7) }
    #expect(page.strokes[0].points[0].x == 5)
    #expect(page.strokes[0].points[0].y == 7)
    #expect(page.strokes[1] == original[1])
    #expect(page.selection.count == 1)
    manager.undo()
    #expect(page.strokes == original)
    manager.redo()
    #expect(page.strokes[0].points[0].x == 5)
  }

  @Test func resizeScalesAroundAnchor() {
    let (page, manager) = makePage()
    let original = page.strokes
    selecting([0], in: page)
    undoable(manager) {
      page.resizeSelection(scaleX: 2, scaleY: 3, anchorX: 0, anchorY: 0)
    }
    #expect(page.strokes[0].points[1].x == 20)
    #expect(page.strokes[0].pen.width == original[0].pen.width)
    manager.undo()
    #expect(page.strokes == original)
    #expect(!page.resizeSelection(scaleX: 0, scaleY: 1, anchorX: 0, anchorY: 0))
  }

  @Test func rotateQuarterTurnAroundCenter() {
    let (page, manager) = makePage()
    let original = page.strokes
    selecting([0], in: page)
    undoable(manager) { page.rotateSelection(by: .pi / 2) }
    let points = page.strokes[0].points
    #expect(abs(points[0].x - 5) < 1e-9 && abs(points[0].y - (-5)) < 1e-9)
    #expect(abs(points[1].x - 5) < 1e-9 && abs(points[1].y - 5) < 1e-9)
    manager.undo()
    #expect(page.strokes == original)
  }

  @Test func copyPasteAddsOffsetCopyOnActiveLayer() {
    let (page, manager) = makePage()
    selecting([1], in: page)
    let clipboard = page.copySelection()
    #expect(clipboard?.strokes.count == 1)
    undoable(manager) { page.paste(clipboard!, dx: 3, dy: 4) }
    #expect(page.strokes.count == 4)
    #expect(page.strokes[3].points[0].x == 3 && page.strokes[3].points[0].y == 24)
    #expect(page.selection == [StrokeReference(layerID: page.activeLayerID, index: 3)])
    manager.undo()
    #expect(page.strokes.count == 3)
    // Undo selects again what was selected before the paste.
    #expect(page.selection.count == 1)
  }

  @Test func duplicateIsOneUndoStep() {
    let (page, manager) = makePage()
    selecting([0, 2], in: page)
    undoable(manager) { page.duplicateSelection(offset: 10) }
    #expect(page.strokes.count == 5)
    #expect(page.selection.count == 2)
    manager.undo()
    #expect(page.strokes.count == 3)
    manager.redo()
    #expect(page.strokes.count == 5)
  }

  @Test func zOrder() {
    let (page, manager) = makePage()
    let original = page.strokes
    selecting([0], in: page)
    undoable(manager) { page.reorderSelection(.toFront) }
    #expect(page.strokes == [original[1], original[2], original[0]])
    #expect(page.selection == [StrokeReference(layerID: page.activeLayerID, index: 2)])
    manager.undo()
    #expect(page.strokes == original)

    selecting([2], in: page)
    undoable(manager) { page.reorderSelection(.toBack) }
    #expect(page.strokes == [original[2], original[0], original[1]])
    selecting([0], in: page)
    undoable(manager) { page.reorderSelection(.forward) }
    #expect(page.strokes == [original[0], original[2], original[1]])
    undoable(manager) { page.reorderSelection(.backward) }
    #expect(page.strokes == [original[2], original[0], original[1]])
    selecting([0], in: page)
    #expect(!page.reorderSelection(.backward))
  }

  @Test func moveSelectionToTheLayerAboveOrBelow() {
    let (page, manager) = makePage()
    let original = page.strokes
    let bottom = page.layers[0].id
    var top = bottom
    undoable(manager) { top = page.addLayer().id }
    page.select([StrokeReference(layerID: bottom, index: 0)])
    undoable(manager) { page.moveSelectionToLayer(up: true) }
    #expect(page.layers[0].strokes == [original[1], original[2]])
    #expect(page.layers[1].strokes == [original[0]])
    #expect(page.selection == [StrokeReference(layerID: top, index: 0)])
    #expect(!page.moveSelectionToLayer(up: true))
    undoable(manager) { page.moveSelectionToLayer(up: false) }
    #expect(page.layers[0].strokes == [original[1], original[2], original[0]])
    #expect(page.layers[1].strokes.isEmpty)
    #expect(page.selection == [StrokeReference(layerID: bottom, index: 2)])
    manager.undo()
    manager.undo()
    #expect(page.layers[0].strokes == original)
  }

  @Test func recolorKeepsOpacityAndUndoes() {
    let (page, manager) = makePage()
    var tinted = stroke(0, 60)
    tinted.pen.color = [0, 0, 0, 0.5]
    undoable(manager) { page.add(tinted) }
    let before = page.strokes
    selecting([3], in: page)
    undoable(manager) { page.recolorSelection([1, 0, 0]) }
    #expect(page.strokes[3].pen.color == [1, 0, 0, 0.5])
    manager.undo()
    #expect(page.strokes == before)
  }

  @Test func strokeWidthUndoes() {
    let (page, manager) = makePage()
    let original = page.strokes
    selecting([0, 1], in: page)
    undoable(manager) { page.setSelectionWidth(6) }
    #expect(page.strokes[0].pen.width == 6 && page.strokes[1].pen.width == 6)
    #expect(page.strokes[2].pen.width == original[2].pen.width)
    manager.undo()
    #expect(page.strokes == original)
    #expect(!page.setSelectionWidth(-1))
  }

  @Test func lineStyleAndFillUndo() {
    let (page, manager) = makePage()
    let original = page.strokes
    selecting([0], in: page)
    undoable(manager) { page.setSelectionDash(.dashed) }
    undoable(manager) { page.setSelectionFill(0.4) }
    #expect(page.strokes[0].pen.dash == .dashed && page.strokes[0].pen.fill == 0.4)
    #expect(page.strokes[1].pen.dash == original[1].pen.dash)
    manager.undo()
    manager.undo()
    #expect(page.strokes == original)
    #expect(!page.setSelectionFill(.nan))
  }

  @Test func emptySelectionDoesNothing() {
    let (page, _) = makePage()
    #expect(!page.moveSelection(dx: 1, dy: 1))
    #expect(!page.rotateSelection(by: 1))
    #expect(!page.duplicateSelection())
  }
}
