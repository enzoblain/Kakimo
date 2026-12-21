import CoreGraphics
import Foundation
import Observation
import Testing

@testable import KakimoKit

@MainActor
struct LayerTests {
  private func stroke(_ x: Double) -> Stroke {
    Stroke(points: [
      StrokePoint(x: x, y: 5, pressure: 1, time: 0),
      StrokePoint(x: x, y: 40, pressure: 1, time: 1),
    ])
  }

  private func makePage() -> (Page, UndoManager) {
    let manager = UndoManager()
    manager.groupsByEvent = false
    return (Page(undoManager: manager), manager)
  }

  private func step(_ manager: UndoManager, _ edit: () -> Void) {
    manager.beginUndoGrouping()
    edit()
    manager.endUndoGrouping()
  }

  @Test func newPageHasOneActiveLayer() {
    let page = Page()
    #expect(page.layers.count == 1)
    #expect(page.activeLayer.id == page.layers[0].id)
    #expect(page.activeLayer.isVisible)
  }

  @Test func strokesGoToTheActiveLayer() {
    let page = Page()
    let first = page.layers[0].id
    page.add(stroke(1))
    let second = page.addLayer().id
    #expect(page.activeLayerID == second)
    page.add(stroke(2))
    #expect(page.layers[0].strokes == [stroke(1)])
    #expect(page.layers[1].strokes == [stroke(2)])
    page.setActiveLayer(first)
    page.add(stroke(3))
    #expect(page.layers[0].strokes == [stroke(1), stroke(3)])
    #expect(page.layers[1].strokes == [stroke(2)])
  }

  @Test func addLayerInsertsAboveTheActiveOne() {
    let page = Page()
    let bottom = page.layers[0].id
    page.addLayer()
    page.setActiveLayer(bottom)
    let middle = page.addLayer()
    #expect(page.layers.map(\.id).dropFirst().first == middle.id)
    #expect(page.layers.count == 3)
  }

  @Test func erasersWorkOnTheActiveLayerOnly() {
    let page = Page()
    page.add(stroke(1))
    page.addLayer()
    page.add(stroke(2))
    page.erase(leaving: [])
    #expect(page.layers[0].strokes == [stroke(1)])
    #expect(page.layers[1].strokes.isEmpty)
  }

  @Test func hiddenLayersAreLeftOutOfVisibleStrokes() {
    let page = Page()
    let bottom = page.layers[0].id
    page.add(stroke(1))
    page.addLayer()
    page.add(stroke(2))
    #expect(page.visibleStrokes == [stroke(1), stroke(2)])
    page.setLayerVisible(false, for: bottom)
    #expect(page.visibleStrokes == [stroke(2)])
    #expect(page.visibleStrokesBelow.isEmpty)
    page.setLayerVisible(true, for: bottom)
    #expect(page.visibleStrokesBelow == [stroke(1)])
  }

  @Test func hiddenLayersDoNotRender() throws {
    let page = Page(size: PageSize(width: 60, height: 50))
    page.add(stroke(30))
    let shown = try #require(
      StrokeRenderer.makeImage(size: page.size) {
        StrokeRenderer.draw(page.visibleStrokes, pen: Pen(width: 6), in: $0)
      })
    page.setLayerVisible(false, for: page.activeLayerID)
    let hidden = try #require(
      StrokeRenderer.makeImage(size: page.size) {
        StrokeRenderer.draw(page.visibleStrokes, pen: Pen(width: 6), in: $0)
      })
    let blank = try #require(StrokeRenderer.makeImage(size: page.size) { _ in })
    #expect(shown.dataProvider?.data != blank.dataProvider?.data)
    #expect(hidden.dataProvider?.data == blank.dataProvider?.data)
  }

  @Test func drawingOnAHiddenLayerShowsIt() {
    let page = Page()
    page.setLayerVisible(false, for: page.activeLayerID)
    page.add(stroke(1))
    #expect(page.activeLayer.isVisible)
  }

  @Test func renameTrimsAndRefusesEmptyNames() {
    let page = Page()
    let id = page.activeLayerID
    #expect(page.renameLayer("  Notes ", for: id))
    #expect(page.activeLayer.name == "Notes")
    #expect(!page.renameLayer("   ", for: id))
    #expect(!page.renameLayer("Notes", for: id))
    #expect(!page.renameLayer("x", for: UUID()))
  }

  @Test func mergeMovesStrokesOntoTheLayerBelow() {
    let page = Page()
    page.add(stroke(1))
    let upper = page.addLayer().id
    page.add(stroke(2))
    #expect(page.mergeLayerDown(upper))
    #expect(page.layers.count == 1)
    #expect(page.layers[0].strokes == [stroke(1), stroke(2)])
    #expect(page.activeLayer.id == page.layers[0].id)
  }

  @Test func bottomLayerCannotMergeDown() {
    let page = Page()
    #expect(!page.mergeLayerDown(page.layers[0].id))
    #expect(!page.mergeLayerDown(UUID()))
  }

  @Test func setActiveLayerRefusesUnknownLayers() {
    let page = Page()
    #expect(!page.setActiveLayer(UUID()))
  }

  @Test func undoRestoresEveryLayerEdit() {
    let (page, manager) = makePage()
    let bottom = page.layers[0].id
    step(manager) { page.add(stroke(1)) }
    step(manager) { page.addLayer() }
    step(manager) { page.setLayerVisible(false, for: bottom) }
    step(manager) { page.renameLayer("Ink", for: bottom) }
    let upper = page.layers[1].id
    step(manager) { page.mergeLayerDown(upper) }
    #expect(page.layers.count == 1)
    manager.undo()
    #expect(page.layers.count == 2)
    manager.undo()
    #expect(page.layers[0].name == "Layer 1")
    manager.undo()
    #expect(page.layers[0].isVisible)
    manager.undo()
    #expect(page.layers.count == 1)
    manager.redo()
    #expect(page.layers.count == 2)
  }

  /// The app marks a document edited when an undo is registered, so hiding and renaming a
  /// layer must register one or autosave would never save them.
  @Test func hidingAndRenamingRegisterUndoSteps() {
    let (page, manager) = makePage()
    let id = page.layers[0].id
    #expect(!manager.canUndo)
    step(manager) { page.setLayerVisible(false, for: id) }
    #expect(manager.canUndo)
    manager.undo()
    #expect(!manager.canUndo)
    step(manager) { page.renameLayer("Notes", for: id) }
    #expect(manager.canUndo)
  }

  @Test func activeLayerFallsBackWhenUndoRemovesIt() {
    let (page, manager) = makePage()
    step(manager) { page.addLayer() }
    manager.undo()
    #expect(page.layers.count == 1)
    #expect(page.activeLayer.id == page.layers[0].id)
  }

  @Test func duplicatedPageKeepsItsLayers() {
    let document = Document()
    document.pages[0].add(stroke(1))
    document.pages[0].addLayer()
    document.pages[0].add(stroke(2))
    let copy = document.duplicatePage(at: 0)
    #expect(copy?.layers == document.pages[0].layers)
    #expect(copy?.activeLayerID == document.pages[0].activeLayerID)
  }

  /// Whether reading `read` is notified by `change`.
  private func notifies(_ read: () -> Void, when change: () -> Void) -> Bool {
    nonisolated(unsafe) var notified = false
    withObservationTracking(read) { notified = true }
    change()
    return notified
  }

  @Test func outlineFollowsNamesAndVisibilityButNotStrokes() {
    let (page, manager) = makePage()
    #expect(page.layerOutline.map(\.id) == page.layers.map(\.id))
    // A stroke changes no layer's name or visibility: menus listing the layers stay as they are.
    #expect(!notifies({ _ = page.layerOutline }, when: { step(manager) { page.add(stroke(10)) } }))
    var added = page.activeLayer
    step(manager) { added = page.addLayer(named: "Notes") }
    #expect(page.layerOutline.map(\.name) == [page.layers[0].name, "Notes"])
    #expect(
      notifies(
        { _ = page.layerOutline },
        when: {
          step(manager) { page.setLayerVisible(false, for: added.id) }
        }))
    #expect(page.layerOutline.last?.isVisible == false)
    #expect(
      notifies(
        { _ = page.layerOutline },
        when: {
          step(manager) { page.renameLayer("Sketch", for: added.id) }
        }))
    #expect(page.layerOutline.last?.name == "Sketch")
  }

  @Test func contentFlagChangesOnlyWhenItFlips() {
    let (page, manager) = makePage()
    #expect(!page.hasSelectableContent)
    #expect(
      notifies({ _ = page.hasSelectableContent }, when: { step(manager) { page.add(stroke(10)) } }))
    #expect(page.hasSelectableContent)
    #expect(
      !notifies({ _ = page.hasSelectableContent }, when: { step(manager) { page.add(stroke(20)) } })
    )
    manager.undo()
    manager.undo()
    #expect(!page.hasSelectableContent)
    #expect(Page(strokes: [stroke(5)]).hasSelectableContent)
  }
}
