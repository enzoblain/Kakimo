import Foundation
import Observation
import Testing

@testable import KakimoKit

/// Counts observation callbacks, which run in a `@Sendable` closure.
private final class Changes: @unchecked Sendable {
  var count = 0
}

@MainActor
struct PageTests {
  private func stroke(_ x: Double) -> Stroke {
    Stroke(points: [
      StrokePoint(x: x, y: 0, pressure: 1, time: 0),
      StrokePoint(x: x, y: 10, pressure: 1, time: 1),
    ])
  }

  private func makePage() -> (Page, UndoManager) {
    let manager = UndoManager()
    manager.groupsByEvent = false
    return (Page(undoManager: manager), manager)
  }

  /// Runs one edit as its own undo group, as one run-loop event would.
  private func step(_ manager: UndoManager, _ edit: () -> Void) {
    manager.beginUndoGrouping()
    edit()
    manager.endUndoGrouping()
  }

  @Test func undoAndRedoAStroke() {
    let (page, manager) = makePage()
    step(manager) { page.add(stroke(1)) }
    #expect(page.strokes.count == 1)
    manager.undo()
    #expect(page.strokes.isEmpty)
    manager.redo()
    #expect(page.strokes == [stroke(1)])
  }

  @Test func undoIsUnlimited() {
    let (page, manager) = makePage()
    for index in 0..<500 { step(manager) { page.add(stroke(Double(index))) } }
    for _ in 0..<500 { manager.undo() }
    #expect(page.strokes.isEmpty)
    for _ in 0..<500 { manager.redo() }
    #expect(page.strokes.count == 500)
  }

  @Test func erasureGestureIsOneStep() {
    let (page, manager) = makePage()
    for x in [1.0, 2, 3] { step(manager) { page.add(stroke(x)) } }
    step(manager) {
      page.beginErasure()
      page.erase(leaving: [stroke(1), stroke(2)])
      page.erase(leaving: [stroke(1)])
      page.endErasure()
    }
    #expect(page.strokes == [stroke(1)])
    manager.undo()
    #expect(page.strokes == [stroke(1), stroke(2), stroke(3)])
    manager.redo()
    #expect(page.strokes == [stroke(1)])
  }

  @Test func erasureThatChangesNothingRecordsNothing() {
    let (page, manager) = makePage()
    step(manager) { page.add(stroke(1)) }
    // No group around it: an empty group would count as an undo step of its own.
    page.beginErasure()
    page.erase(leaving: page.strokes)
    page.endErasure()
    manager.undo()
    #expect(page.strokes.isEmpty)
    #expect(!manager.canUndo)
  }

  @Test func newEditClearsRedo() {
    let (page, manager) = makePage()
    step(manager) { page.add(stroke(1)) }
    manager.undo()
    step(manager) { page.add(stroke(2)) }
    #expect(!manager.canRedo)
    #expect(page.strokes == [stroke(2)])
  }

  @Test func actionNamesFollowTheStep() {
    let (page, manager) = makePage()
    step(manager) { page.add(stroke(1)) }
    #expect(manager.undoActionName == "Draw")
    step(manager) { page.erase(leaving: []) }
    #expect(manager.undoActionName == "Erase")
  }

  @Test func withoutUndoManagerEditsStillApply() {
    let page = Page()
    page.add(stroke(1))
    page.erase(leaving: [])
    #expect(page.strokes.isEmpty)
  }

  @Test func undoNotifiesObservers() {
    let (page, manager) = makePage()
    step(manager) { page.add(stroke(1)) }
    let changes = Changes()
    withObservationTracking {
      _ = page.strokes
    } onChange: {
      changes.count += 1
    }
    manager.undo()
    #expect(changes.count == 1)
  }
}

@MainActor
struct PageSettingsTests {
  @Test func backgroundChangeUndoesAndRedoes() {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let page = Page(undoManager: manager)
    manager.beginUndoGrouping()
    page.setBackground(PageBackground(style: .grid))
    manager.endUndoGrouping()
    #expect(page.background.style == .grid)
    manager.undo()
    #expect(page.background == .plain)
    manager.redo()
    #expect(page.background.style == .grid)
  }

  @Test func sizeChangeUndoesAndKeepsStrokes() {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let stroke = Stroke(points: [StrokePoint(x: 1, y: 2)])
    let page = Page(strokes: [stroke], undoManager: manager)
    manager.beginUndoGrouping()
    page.setSize(.letter)
    manager.endUndoGrouping()
    #expect(page.size == .letter && page.strokes == [stroke])
    manager.undo()
    #expect(page.size == .a4)
  }

  @Test func settingTheSameBackgroundRecordsNothing() {
    let manager = UndoManager()
    let page = Page(undoManager: manager)
    page.setBackground(.plain)
    #expect(!manager.canUndo)
  }
}
