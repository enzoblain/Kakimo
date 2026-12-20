import KakimoKit
import Testing

@testable import Kakimo

@MainActor
@Suite struct ToolStyleTests {
  @Test func savedStylesOverrideTheDefaults() {
    let thick = Pen(color: [1, 0, 0, 1], width: 5.67)
    let styles = DrawingTool.savedStyles(["pen": thick])
    #expect(styles[.pen] == thick)
    #expect(styles[.highlighter] == .highlighter)
    #expect(styles[.partialEraser]?.width == ToolSizes.defaultEraser)
  }

  @Test func stylesRoundTripThroughTheirNames() {
    let styles = DrawingTool.savedStyles(["strokeEraser": Pen(width: 18)])
    let saved = DrawingTool.stylesToSave(styles)
    #expect(Set(saved.keys) == ["pen", "highlighter", "whiteout", "partialEraser", "strokeEraser"])
    #expect(DrawingTool.savedStyles(saved) == styles)
  }

  @Test func shapeToolsChooseTheirInkAndErasersHaveASize() {
    #expect(DrawingTool.shape(.line).isShapeLike && DrawingTool.recognizer.isShapeLike)
    #expect(!DrawingTool.pen.isShapeLike && !DrawingTool.highlighter.isShapeLike)
    #expect(DrawingTool.partialEraser.hasSize && !DrawingTool.hand.hasSize)
  }
}
