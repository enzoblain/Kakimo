import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct PagesLayersParityTests {
  private func stroke(_ x: Double) -> Stroke {
    Stroke(points: [
      StrokePoint(x: x, y: 5, pressure: 1, time: 0),
      StrokePoint(x: x, y: 40, pressure: 1, time: 1),
    ])
  }

  private func manager() -> UndoManager {
    let manager = UndoManager()
    manager.groupsByEvent = false
    return manager
  }

  private func step(_ manager: UndoManager, _ edit: () -> Void) {
    manager.beginUndoGrouping()
    edit()
    manager.endUndoGrouping()
  }

  @Test func addLayerBelowGoesUnderTheActiveLayer() {
    let page = Page()
    let first = page.layers[0].id
    let below = page.addLayer(below: true)
    #expect(page.layers.map(\.id) == [below.id, first])
    #expect(page.activeLayerID == below.id)
  }

  @Test func removeLayerKeepsOneAndMovesTheActiveLayer() {
    let undo = manager()
    let page = Page(undoManager: undo)
    let first = page.layers[0].id
    #expect(!page.removeLayer(first))
    var second = UUID()
    step(undo) { second = page.addLayer().id }
    step(undo) { #expect(page.removeLayer(second)) }
    #expect(page.layers.map(\.id) == [first])
    #expect(page.activeLayerID == first)
    undo.undo()
    #expect(page.layers.count == 2)
  }

  @Test func duplicateLayerCopiesStrokesAboveIt() {
    let page = Page()
    page.add(stroke(1))
    let copy = page.duplicateLayer(page.layers[0].id)
    #expect(copy != nil)
    #expect(page.layers.count == 2)
    #expect(page.layers[1].id == copy?.id)
    #expect(page.layers[1].strokes == page.layers[0].strokes)
    #expect(page.activeLayerID == copy?.id)
    #expect(page.duplicateLayer(UUID()) == nil)
  }

  @Test func moveLayerStopsAtTheEnds() {
    let page = Page()
    let bottom = page.layers[0].id
    let top = page.addLayer().id
    #expect(!page.moveLayer(top, up: true))
    #expect(!page.moveLayer(bottom, up: false))
    #expect(page.moveLayer(bottom, up: true))
    #expect(page.layers.map(\.id) == [top, bottom])
  }

  @Test func showAndHideAllLayersAreOneUndoStep() {
    let undo = manager()
    let page = Page(undoManager: undo)
    step(undo) { page.addLayer() }
    step(undo) { #expect(page.setAllLayersVisible(false)) }
    #expect(page.layers.allSatisfy { !$0.isVisible })
    #expect(!page.setAllLayersVisible(false))
    undo.undo()
    #expect(page.layers.allSatisfy { $0.isVisible })
  }

  @Test func layerNavigationStopsAtTheEnds() {
    let page = Page()
    let bottom = page.layers[0].id
    let top = page.addLayer().id
    #expect(!page.activateLayer(offsetBy: 1))
    #expect(page.activateLayer(offsetBy: -1))
    #expect(page.activeLayerID == bottom)
    #expect(page.activateLayer(offsetBy: 5))
    #expect(page.activeLayerID == top)
  }

  @Test func insertPageGoesWhereAsked() {
    let document = Document(pages: [Page(size: .a5), Page(size: .a4)])
    let before = document.insertPage(at: 0)
    #expect(document.pages.first === before)
    #expect(before.size == .a5)
    let middle = document.insertPage(at: 2)
    #expect(document.pages[2] === middle)
    #expect(document.pages.count == 4)
    let end = document.addPage()
    #expect(document.pages.last === end)
  }

  @Test func paperOnAllPagesIsOneUndoStep() {
    let undo = manager()
    let document = Document(pages: [Page(), Page()], undoManager: undo)
    let paper = PageBackground(style: .grid)
    step(undo) { document.setBackgroundOnAllPages(paper) }
    #expect(document.pages.allSatisfy { $0.background == paper })
    undo.undo()
    #expect(document.pages.allSatisfy { $0.background == .plain })
  }

  @Test func undoSelectsTheRestoredStrokes() {
    let undo = manager()
    let page = Page(undoManager: undo)
    step(undo) { page.add(stroke(10)) }
    let reference = StrokeReference(layerID: page.layers[0].id, index: 0)
    page.select([reference])
    step(undo) { #expect(page.moveSelection(dx: 20, dy: 0)) }
    page.select([reference])
    undo.undo()
    #expect(page.selection == [reference])
    undo.redo()
    #expect(page.selection == [reference])
  }
}

struct PageShortcutTests {
  @Test func deletePageShortcutIsValidAndPrintsItsKey() {
    let shortcut = ShortcutCommand.deletePage.defaultShortcut
    #expect(shortcut.isValid)
    #expect(shortcut.display == "⇧⌘⌫")
  }

  @Test func legalAndA3ArePortrait() {
    #expect(PageSize.legal.height > PageSize.legal.width)
    #expect(PageSize.a3.height > PageSize.a3.width)
  }
}

@MainActor
struct UndoSelectionTests {
  @Test func undoingACutSelectsTheStrokeAndTheObjectAgain() {
    let undo = UndoManager()
    undo.groupsByEvent = false
    let page = Page(undoManager: undo)
    let line = Stroke(points: [
      StrokePoint(x: 5, y: 5, pressure: 1, time: 0),
      StrokePoint(x: 5, y: 40, pressure: 1, time: 1),
    ])
    undo.beginUndoGrouping()
    page.add(line)
    undo.endUndoGrouping()
    undo.beginUndoGrouping()
    page.add(PageImage(attachment: "a.png", rect: CGRect(x: 100, y: 100, width: 20, height: 10)))
    undo.endUndoGrouping()
    page.selectAll()
    undo.beginUndoGrouping()
    #expect(page.cutSelection() != nil)
    undo.endUndoGrouping()
    #expect(!page.hasSelection)
    undo.undo()
    #expect(page.selection.count == 1)
    #expect(page.selectedObjects.count == 1)
    undo.redo()
    #expect(!page.hasSelection)
  }
}
