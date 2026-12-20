import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct InsertSpaceTests {
  private func stroke(_ y: Double) -> Stroke {
    Stroke(points: [StrokePoint(x: 0, y: y), StrokePoint(x: 10, y: y + 5, time: 1)])
  }

  private func top(_ stroke: Stroke) -> Double { stroke.bounds?.minY ?? .nan }

  @Test func movesOnlyStrokesBelowThePoint() {
    let document = Document(pages: [Page(strokes: [stroke(10), stroke(100), stroke(200)])])
    #expect(document.insertSpace(at: 50, amount: 30, onPage: 0))
    #expect(document.pages[0].allStrokes.map(top) == [10, 130, 230])
  }

  @Test func pushesStrokesOntoTheNextPage() {
    let height = PageSize.a4.height
    let document = Document(pages: [
      Page(strokes: [stroke(100), stroke(height - 20)]), Page(strokes: [stroke(5)]),
    ])
    #expect(document.insertSpace(at: 50, amount: 100, onPage: 0))
    #expect(document.pages[0].allStrokes.map(top) == [200])
    #expect(document.pages[1].allStrokes.map(top).sorted() == [80, 105])
    #expect(document.pages[1].layers.count == 1)
    #expect(document.pages[1].layers[0].strokes.count == 2)
  }

  @Test func addsAPageWhenTheDocumentEnds() {
    let height = PageSize.a4.height
    let document = Document(pages: [Page(strokes: [stroke(height - 10)])])
    document.insertSpace(at: 0, amount: 50, onPage: 0)
    #expect(document.pages.count == 2)
    #expect(document.pages[0].allStrokes.isEmpty)
    #expect(document.pages[1].allStrokes.map(top) == [40])
    #expect(document.pages[1].layers.count == 1)
  }

  @Test func rejectsInvalidInput() {
    let document = Document()
    #expect(!document.insertSpace(at: 0, amount: 0, onPage: 0))
    #expect(!document.insertSpace(at: 0, amount: 10, onPage: 3))
  }

  @Test func undoRestoresEveryPageInOneStep() {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let height = PageSize.a4.height
    let document = Document(
      pages: [Page(strokes: [stroke(height - 10)]), Page(strokes: [stroke(5)])],
      undoManager: manager)
    document.insertSpace(at: 0, amount: 50, onPage: 0)
    #expect(document.pages[1].allStrokes.count == 2)
    manager.undo()
    #expect(document.pages[0].allStrokes.map(top) == [height - 10])
    #expect(document.pages[1].allStrokes.map(top) == [5])
    manager.redo()
    #expect(document.pages[1].allStrokes.count == 2)
  }
}

extension Page {
  fileprivate var allStrokes: [Stroke] { layers.flatMap(\.strokes) }
}
