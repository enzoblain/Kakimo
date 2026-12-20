import AppKit
import KakimoKit
import Testing

@testable import Kakimo

@MainActor
struct SelectionUITests {
  private let box = StrokeBounds(minX: 100, minY: 100, maxX: 200, maxY: 140)

  @Test func cornerHandleScalesAroundTheOppositeCorner() {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .bottomRight, from: CGPoint(x: 200, y: 140), to: CGPoint(x: 300, y: 180))
    #expect(edit == .resize(scaleX: 2, scaleY: 2, anchorX: 100, anchorY: 100))
  }

  @Test func edgeHandleScalesOneAxis() {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .left, from: CGPoint(x: 100, y: 120), to: CGPoint(x: 150, y: 120))
    #expect(edit == .resize(scaleX: 0.5, scaleY: 1, anchorX: 200, anchorY: 120))
  }

  @Test func cornerHandleKeepsTheAspectRatio() {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .bottomRight, from: CGPoint(x: 200, y: 140), to: CGPoint(x: 300, y: 150),
      keepsAspectRatio: true)
    #expect(edit == .resize(scaleX: 2, scaleY: 2, anchorX: 100, anchorY: 100))
  }

  @Test func sideHandleStretchesOneAxisEvenWhenKeepingTheAspectRatio() {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .right, from: CGPoint(x: 200, y: 120), to: CGPoint(x: 300, y: 120),
      keepsAspectRatio: true)
    #expect(edit == .resize(scaleX: 2, scaleY: 1, anchorX: 100, anchorY: 120))
  }

  @Test func resizeSnapsTheDraggedEdgeToTheGrid() {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .right, from: CGPoint(x: 200, y: 120), to: CGPoint(x: 296, y: 120),
      gridSpacing: 50)
    #expect(edit == .resize(scaleX: 2, scaleY: 1, anchorX: 100, anchorY: 120))
  }

  @Test func moveSnapsTheTopLeftCornerToTheGrid() {
    let geometry = SelectionGeometry(box: box)
    #expect(geometry.move(dx: 22, dy: -3, gridSpacing: 14) == .move(dx: 26, dy: -2))
    #expect(geometry.move(dx: 22, dy: -3) == .move(dx: 22, dy: -3))
    #expect(geometry.move(dx: 0, dy: 0) == nil)
  }

  @Test func arrowKeysNudgeByThreeOneOrTenPoints() {
    #expect(
      SelectionGeometry.nudge(direction: (1, 0), small: false, large: false) == .move(dx: 3, dy: 0))
    #expect(
      SelectionGeometry.nudge(direction: (0, -1), small: true, large: false) == .move(dx: 0, dy: -1)
    )
    #expect(
      SelectionGeometry.nudge(direction: (0, 1), small: false, large: true) == .move(dx: 0, dy: 10))
  }

  @Test func draggingAcrossTheBoxKeepsAMinimumScale() {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .right, from: CGPoint(x: 200, y: 120), to: CGPoint(x: 0, y: 120))
    #expect(edit == .resize(scaleX: 0.05, scaleY: 1, anchorX: 100, anchorY: 120))
  }

  @Test func rotateHandleTurnsAroundTheCenter() throws {
    let geometry = SelectionGeometry(box: box)
    let top = geometry.position(of: .rotate)
    // The center is (150, 120): dragging from straight above to straight right is a quarter turn.
    let edit = geometry.edit(dragging: .rotate, from: top, to: CGPoint(x: 250, y: 120))
    guard case .rotate(let angle) = edit else { Issue.record("no rotation"); return }
    #expect(abs(angle - .pi / 2) < 1e-9)
  }

  @Test func rotationSnapsToFifteenDegrees() throws {
    let geometry = SelectionGeometry(box: box)
    let edit = geometry.edit(
      dragging: .rotate, from: CGPoint(x: 150, y: 80), to: CGPoint(x: 190, y: 85),
      snapsAngle: true)
    guard case .rotate(let angle) = edit else { Issue.record("no rotation"); return }
    let step = Double.pi / 12
    #expect(abs(angle / step - (angle / step).rounded()) < 1e-9)
  }

  @Test func handlesAreFoundWithinReach() {
    let geometry = SelectionGeometry(box: box)
    #expect(geometry.handle(at: CGPoint(x: 102, y: 99), tolerance: 7) == .topLeft)
    #expect(geometry.handle(at: CGPoint(x: 150, y: 120), tolerance: 7) == nil)
  }

  @Test func dragEditsUndoAsOneStep() {
    let manager = UndoManager()
    manager.groupsByEvent = false
    let page = Page(
      strokes: [Stroke(points: [StrokePoint(x: 0, y: 0), StrokePoint(x: 10, y: 0, time: 1)])],
      undoManager: manager)
    let original = page.strokes
    for edit in [
      SelectionEdit.move(dx: 5, dy: 5),
      .resize(scaleX: 2, scaleY: 2, anchorX: 0, anchorY: 0),
      .rotate(angle: 1),
    ] {
      // Undo clears the selection, as any layer change does.
      page.select([StrokeReference(layerID: page.activeLayerID, index: 0)])
      manager.beginUndoGrouping()
      page.apply(edit)
      manager.endUndoGrouping()
      #expect(page.strokes != original)
      manager.undo()
      #expect(page.strokes == original)
    }
  }

  @Test func strokesRoundTripThroughThePasteboard() throws {
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("app.kakimo.tests.\(UUID())"))
    defer { pasteboard.releaseGlobally() }
    #expect(StrokePasteboard.read(from: pasteboard) == nil)
    #expect(!StrokePasteboard.hasStrokes(in: pasteboard))
    let clipboard = StrokeClipboard(strokes: [
      Stroke(points: [StrokePoint(x: 1, y: 2), StrokePoint(x: 30, y: 40, time: 1)])
    ])
    #expect(StrokePasteboard.write(clipboard, to: pasteboard))
    #expect(StrokePasteboard.hasStrokes(in: pasteboard))
    #expect(StrokePasteboard.read(from: pasteboard) == clipboard)
    // Other apps get the ink as a picture cropped to it, at twice its size.
    let png = try #require(pasteboard.data(forType: .png))
    let image = try #require(NSBitmapImageRep(data: png))
    #expect(image.pixelsWide > 58 && image.pixelsHigh > 76)
    #expect(StrokePasteboard.png(of: []) == nil)
  }

  @Test func objectsAndLegacyStrokeListsReadFromThePasteboard() throws {
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("app.kakimo.tests.\(UUID())"))
    defer { pasteboard.releaseGlobally() }
    let clipboard = StrokeClipboard(
      strokes: [], textBoxes: [TextBox(text: "Hello", x: 10, y: 10)],
      images: [PageImage(attachment: "a.png", rect: CGRect(x: 0, y: 0, width: 4, height: 4))],
      attachments: ["a.png": Data([1, 2, 3])])
    #expect(StrokePasteboard.write(clipboard, to: pasteboard))
    #expect(StrokePasteboard.read(from: pasteboard) == clipboard)
    // Earlier versions wrote a bare list of strokes.
    let strokes = [Stroke(points: [StrokePoint(x: 1, y: 2), StrokePoint(x: 3, y: 4, time: 1)])]
    pasteboard.clearContents()
    pasteboard.setData(try JSONEncoder().encode(strokes), forType: StrokePasteboard.type)
    #expect(StrokePasteboard.read(from: pasteboard)?.strokes == strokes)
  }

  @Test func everyToolHasAShortcutCommandOfItsOwn() {
    let tools =
      DrawingTool.mainTools + DrawingTool.shapeTools + DrawingTool.selectionTools
      + DrawingTool.geometryTools + [.verticalSpace]
    #expect(Set(tools.map(\.command)).count == tools.count)
    #expect(Set(tools.map(\.systemImage)).count == tools.count)
  }
}
