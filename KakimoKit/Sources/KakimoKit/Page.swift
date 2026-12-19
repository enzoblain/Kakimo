import Foundation
import Observation

/// The strokes of one page, with unlimited undo and redo.
///
/// Every edit is recorded on an `UndoManager` as the strokes before and after it, so undo and
/// redo are exact whatever the edit was (a stroke, a partial erasure that split several strokes,
/// a whole-stroke erasure). Strokes are value types with copy-on-write storage, so a snapshot
/// shares memory with the page until the edit actually changes a stroke.
///
/// The page is observable: undo and redo change `strokes` outside any view event, and SwiftUI
/// only redraws the canvas if it can see that change.
@MainActor @Observable
public final class Page: Identifiable {
  /// The strokes, in drawing order.
  public private(set) var strokes: [Stroke]

  /// The page size.
  public var size: PageSize

  /// Where edits are recorded. The window's manager makes ⌘Z and ⇧⌘Z work through the Edit
  /// menu; with `nil`, edits apply but cannot be undone.
  @ObservationIgnored public var undoManager: UndoManager?

  /// The strokes as they were when the open erasure gesture started, `nil` between gestures.
  @ObservationIgnored private var erasureStart: [Stroke]?

  /// Creates a page.
  ///
  /// - Parameters:
  ///   - size: The page size.
  ///   - strokes: The strokes already on the page, in drawing order.
  ///   - undoManager: Where edits are recorded for undo.
  public init(size: PageSize = .a4, strokes: [Stroke] = [], undoManager: UndoManager? = nil) {
    self.size = size
    self.strokes = strokes
    self.undoManager = undoManager
  }

  /// Adds a finished stroke on top of the others, as one undo step.
  ///
  /// - Parameter stroke: The stroke to add.
  public func add(_ stroke: Stroke) {
    replace(with: strokes + [stroke], actionName: "Draw")
  }

  /// Applies one move of an eraser. All moves between ``beginErasure()`` and ``endErasure()``
  /// become a single undo step, so one sweep of the pen undoes in one ⌘Z, not one per event.
  ///
  /// - Parameter remaining: The strokes left after the move. Outside a gesture it is its own
  ///   undo step.
  public func erase(leaving remaining: [Stroke]) {
    if erasureStart == nil {
      replace(with: remaining, actionName: "Erase")
    } else {
      strokes = remaining
    }
  }

  /// Starts grouping the following ``erase(leaving:)`` calls into one undo step.
  public func beginErasure() {
    if erasureStart == nil { erasureStart = strokes }
  }

  /// Ends the erasure gesture and records it, unless it removed nothing.
  public func endErasure() {
    guard let start = erasureStart else { return }
    erasureStart = nil
    guard start != strokes else { return }
    record(from: start, to: strokes, actionName: "Erase")
  }

  /// Replaces the strokes and records the change.
  private func replace(with new: [Stroke], actionName: String) {
    let old = strokes
    strokes = new
    record(from: old, to: new, actionName: actionName)
  }

  /// Registers the undo that restores `old`; running it registers the redo that restores `new`.
  private func record(from old: [Stroke], to new: [Stroke], actionName: String) {
    guard let undoManager else { return }
    undoManager.registerUndo(withTarget: self) { page in
      MainActor.assumeIsolated {
        page.strokes = old
        page.record(from: new, to: old, actionName: actionName)
      }
    }
    // During an undo the manager is filling its redo stack, and the name belongs to that step.
    if !undoManager.isUndoing && !undoManager.isRedoing {
      undoManager.setActionName(actionName)
    }
  }
}
