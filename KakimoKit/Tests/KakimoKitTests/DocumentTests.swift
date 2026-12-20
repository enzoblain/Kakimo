import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct DocumentTests {
  private func makeDocument(pageCount: Int = 3) -> (Document, UndoManager) {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let pages = (0..<pageCount).map { Page(size: PageSize(width: Double($0 + 1), height: 1)) }
    return (Document(pages: pages, undoManager: manager), manager)
  }

  private func step(_ manager: UndoManager, _ edit: () -> Void) {
    manager.beginUndoGrouping()
    edit()
    manager.endUndoGrouping()
  }

  private func widths(_ document: Document) -> [Double] { document.pages.map(\.size.width) }

  @Test func startsWithOnePage() {
    #expect(Document().pages.count == 1)
  }

  @Test func addAppendsAtTheEndWithTheLastPageSize() {
    let (document, manager) = makeDocument()
    var added: Page?
    step(manager) { added = document.addPage() }
    #expect(document.pages.count == 4)
    #expect(document.pages.last === added)
    #expect(added?.size == PageSize(width: 3, height: 1))
    #expect(added?.undoManager === manager)
  }

  @Test func addAcceptsAnExplicitSize() {
    let (document, manager) = makeDocument()
    step(manager) { document.addPage(size: .a4) }
    #expect(document.pages.last?.size == .a4)
  }

  @Test func deleteRemovesThePage() {
    let (document, manager) = makeDocument()
    step(manager) { #expect(document.deletePage(at: 1)) }
    #expect(widths(document) == [1, 3])
  }

  @Test func theLastPageCannotBeDeleted() {
    let (document, manager) = makeDocument(pageCount: 1)
    #expect(!document.deletePage(at: 0))
    #expect(document.pages.count == 1)
    #expect(!manager.canUndo)
  }

  @Test func deleteIgnoresOutOfRangeIndexes() {
    let (document, _) = makeDocument()
    #expect(!document.deletePage(at: 3))
    #expect(!document.deletePage(at: -1))
    #expect(document.pages.count == 3)
  }

  @Test func duplicateInsertsACopyAfterThePage() {
    let (document, manager) = makeDocument()
    let stroke = Stroke(points: [
      StrokePoint(x: 0, y: 0, pressure: 1, time: 0), StrokePoint(x: 1, y: 1, pressure: 1, time: 1),
    ])
    step(manager) { document.pages[1].add(stroke) }
    var copy: Page?
    step(manager) { copy = document.duplicatePage(at: 1) }
    #expect(widths(document) == [1, 2, 2, 3])
    #expect(document.pages[2] === copy)
    #expect(copy !== document.pages[1])
    #expect(copy?.strokes == [stroke])
  }

  @Test func duplicateIsIndependentOfTheOriginal() {
    let (document, manager) = makeDocument()
    var copy: Page?
    step(manager) { copy = document.duplicatePage(at: 0) }
    step(manager) { copy?.add(Stroke(points: [StrokePoint(x: 0, y: 0, pressure: 1, time: 0)])) }
    #expect(document.pages[0].strokes.isEmpty)
  }

  @Test func duplicateRejectsOutOfRangeIndexes() {
    let (document, _) = makeDocument()
    #expect(document.duplicatePage(at: 5) == nil)
  }

  @Test func moveReorders() {
    let (document, manager) = makeDocument()
    step(manager) { #expect(document.movePage(from: 0, to: 2)) }
    #expect(widths(document) == [2, 3, 1])
    step(manager) { #expect(document.movePage(from: 2, to: 0)) }
    #expect(widths(document) == [1, 2, 3])
  }

  @Test func moveRejectsNoOpsAndOutOfRange() {
    let (document, manager) = makeDocument()
    #expect(!document.movePage(from: 1, to: 1))
    #expect(!document.movePage(from: 0, to: 3))
    #expect(!document.movePage(from: -1, to: 0))
    #expect(!manager.canUndo)
  }

  @Test func everyOperationUndoesAndRedoes() {
    let (document, manager) = makeDocument()
    let operations: [(String, () -> Void)] = [
      ("Add Page", { document.addPage() }),
      ("Delete Page", { document.deletePage(at: 0) }),
      ("Duplicate Page", { document.duplicatePage(at: 1) }),
      ("Move Page", { document.movePage(from: 0, to: 2) }),
    ]
    for (name, operation) in operations {
      let before = document.pages.map(ObjectIdentifier.init)
      step(manager, operation)
      let after = document.pages.map(ObjectIdentifier.init)
      #expect(after != before, "\(name) changed nothing")
      #expect(manager.undoActionName == name)
      manager.undo()
      #expect(document.pages.map(ObjectIdentifier.init) == before, "undo of \(name)")
      manager.redo()
      #expect(document.pages.map(ObjectIdentifier.init) == after, "redo of \(name)")
    }
  }

  @Test func undoingADeleteRestoresThePageWithItsStrokes() {
    let (document, manager) = makeDocument()
    let page = document.pages[1]
    step(manager) { page.add(Stroke(points: [StrokePoint(x: 0, y: 0, pressure: 1, time: 0)])) }
    step(manager) { document.deletePage(at: 1) }
    manager.undo()
    #expect(document.pages[1] === page)
    #expect(page.strokes.count == 1)
  }

  @Test func settingTheUndoManagerReachesEveryPage() {
    let document = Document(pages: [Page(), Page()])
    let manager = UndoManager()
    document.undoManager = manager
    #expect(document.pages.allSatisfy { $0.undoManager === manager })
  }
}
