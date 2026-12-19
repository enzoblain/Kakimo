import Foundation
import Testing

@testable import KakimoKit

@MainActor
struct PageTemplateTests {
  private let grid = PageTemplate(
    name: "Grid", size: .letter.rotated,
    background: PageBackground(style: .grid, spacing: 10))

  private func tempURL() -> URL {
    FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString).appendingPathComponent("t.json")
  }

  @Test func pageSavesItsSetupAndNewPagesFollowTemplate() {
    let page = Page(size: .a5, background: PageBackground(style: .dots))
    let template = page.template(named: "Dots")
    let document = Document(template: template)
    #expect(document.pages[0].size == .a5)
    #expect(document.pages[0].background.style == .dots)
    let added = document.addPage(template: grid)
    #expect(added.size == grid.size)
    #expect(added.background == grid.background)
  }

  @Test func applyingKeepsStrokes() {
    let page = Page(strokes: [Stroke(points: [StrokePoint(x: 1, y: 1), StrokePoint(x: 2, y: 2)])])
    page.apply(grid)
    #expect(page.size == grid.size)
    #expect(page.background == grid.background)
    #expect(page.strokes.count == 1)
  }

  @Test func persistsAcrossLaunches() throws {
    let url = tempURL()
    let store = PageTemplateStore(url: url)
    #expect(store.defaultTemplate == .blank)
    try store.save(grid)
    try store.setDefault(grid.id)
    let reopened = PageTemplateStore(url: url)
    #expect(reopened.templates == [grid])
    #expect(reopened.defaultTemplate == grid)
  }

  @Test func deletingDefaultFallsBackToBlank() throws {
    let store = PageTemplateStore(url: tempURL())
    try store.save(grid)
    try store.setDefault(grid.id)
    try store.delete(grid.id)
    #expect(store.templates.isEmpty)
    #expect(store.defaultTemplate == .blank)
  }

  @Test func unreadableFileGivesEmptyStore() throws {
    let url = tempURL()
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("nope".utf8).write(to: url)
    #expect(PageTemplateStore(url: url).templates.isEmpty)
  }
}
