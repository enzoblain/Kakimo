import KakimoKit
import SwiftUI

/// The name, symbol and shortcut of each tool, shared by the toolbar, the Tools menu and the
/// floating toolbox so they always agree.
extension DrawingTool {
  /// The tools of the toolbar's main group, in order.
  static let mainTools: [DrawingTool] = [
    .pen, .highlighter, .partialEraser, .strokeEraser, .whiteout, .text, .image, .latex,
    .selectText, .hand, .laser,
  ]

  /// The tools of the Shapes pull-down, in order.
  static let shapeTools: [DrawingTool] = [
    .shape(.line), .shape(.rectangle), .shape(.ellipse), .shape(.arrow), .shape(.doubleArrow),
    .shape(.axes), .spline, .recognizer,
  ]

  /// The tools of the Selection pull-down, in order.
  static let selectionTools: [DrawingTool] = [.selectObject, .selectRectangle, .selectLasso]

  /// The tools of the Geometry pull-down, in order.
  static let geometryTools: [DrawingTool] = [.setSquare, .compass]

  /// The name shown in menus, tooltips and to VoiceOver.
  var title: LocalizedStringKey {
    switch self {
    case .pen: "Pen"
    case .partialEraser: "Eraser"
    case .strokeEraser: "Stroke Eraser"
    case .highlighter: "Highlighter"
    case .whiteout: "Whiteout"
    case .laser: "Laser Pointer"
    case .shape(.line): "Line"
    case .shape(.rectangle): "Rectangle"
    case .shape(.ellipse): "Ellipse"
    case .shape(.arrow): "Arrow"
    case .shape(.doubleArrow): "Double Arrow"
    case .shape(.axes): "Axes"
    case .spline: "Spline"
    case .recognizer: "Shape Recognition"
    case .setSquare: "Set Square"
    case .compass: "Compass"
    case .selectObject: "Select Object"
    case .selectRectangle: "Select Rectangle"
    case .selectLasso: "Select Lasso"
    case .verticalSpace: "Vertical Space"
    case .selectText: "Select Text"
    case .hand: "Hand"
    case .text: "Text"
    case .image: "Image"
    case .latex: "Formula"
    }
  }

  /// The SF Symbol drawn for the tool.
  var systemImage: String {
    switch self {
    case .pen: "pencil.tip"
    case .partialEraser: "eraser"
    case .strokeEraser: "eraser.line.dashed"
    case .highlighter: "highlighter"
    case .whiteout: "square.fill"
    case .laser: "dot.radiowaves.left.and.right"
    case .shape(.line): "line.diagonal"
    case .shape(.rectangle): "rectangle"
    case .shape(.ellipse): "circle"
    case .shape(.arrow): "arrow.right"
    case .shape(.doubleArrow): "arrow.left.arrow.right"
    case .shape(.axes): "chart.xyaxis.line"
    case .spline: "point.topleft.down.to.point.bottomright.curvepath"
    case .recognizer: "wand.and.sparkles"
    case .setSquare: "triangle"
    case .compass: "circle.dotted"
    case .selectObject: "cursorarrow.click"
    case .selectRectangle: "rectangle.dashed"
    case .selectLasso: "lasso"
    case .verticalSpace: "arrow.up.and.down.text.horizontal"
    case .selectText: "text.cursor"
    case .hand: "hand.point.up"
    case .text: "textformat"
    case .image: "photo"
    case .latex: "function"
    }
  }

  /// The menu command that picks the tool, whose shortcut the user can change.
  var command: ShortcutCommand {
    switch self {
    case .pen: .toolPen
    case .partialEraser: .toolEraser
    case .strokeEraser: .toolStrokeEraser
    case .highlighter: .toolHighlighter
    case .whiteout: .toolWhiteout
    case .laser: .toolLaser
    case .shape(.line): .toolLine
    case .shape(.rectangle): .toolRectangle
    case .shape(.ellipse): .toolEllipse
    case .shape(.arrow): .toolArrow
    case .shape(.doubleArrow): .toolDoubleArrow
    case .shape(.axes): .toolAxes
    case .spline: .toolSpline
    case .recognizer: .toolRecognizer
    case .setSquare: .toolSetSquare
    case .compass: .toolCompass
    case .selectObject: .toolSelectObject
    case .selectRectangle: .toolSelectRectangle
    case .selectLasso: .toolSelectLasso
    case .verticalSpace: .toolVerticalSpace
    case .selectText: .toolSelectText
    case .hand: .toolHand
    case .text: .toolText
    case .image: .toolImage
    case .latex: .toolFormula
    }
  }

  /// The tooltip: what the tool does, with its current shortcut.
  @MainActor var help: Text {
    ToolHelp.text(title, command: command)
  }
}

/// Builds tooltips that end with a command's current shortcut, as Mac apps show them.
enum ToolHelp {
  /// The title followed by the shortcut in parentheses, or the title alone when the user
  /// removed the shortcut.
  ///
  /// - Parameters:
  ///   - title: What the control is.
  ///   - command: The menu command with the same effect.
  /// - Returns: The tooltip text.
  @MainActor
  static func text(_ title: LocalizedStringKey, command: ShortcutCommand) -> Text {
    if let shortcut = ShortcutStore.shared.map.shortcut(for: command) {
      Text("\(Text(title)) (\(shortcut.display))")
    } else {
      Text(title)
    }
  }
}

/// The Tools menu's commands of the focused document window.
struct ToolActions {
  /// The selected tool.
  var tool: Binding<DrawingTool>
  /// Whether the set square is laid on the page, over the selected tool.
  var showsSetSquare: Binding<Bool>
  /// Returns to the default pen.
  var resetToDefault: () -> Void
  /// The tool the Size and Line Style menus act on.
  var styleTool: DrawingTool = .pen
  /// The style of `styleTool`.
  var pen: Binding<Pen> = .constant(.standard)
  /// Gives the selected strokes the line style just chosen.
  var applyDash: (Pen.Dash) -> Void = { _ in }
}

private struct ToolActionsKey: FocusedValueKey {
  typealias Value = ToolActions
}

extension FocusedValues {
  /// The focused window's tool commands, `nil` when no document is focused.
  var toolActions: ToolActions? {
    get { self[ToolActionsKey.self] }
    set { self[ToolActionsKey.self] = newValue }
  }
}

/// The Tools menu: every tool, with a check mark on the selected one and its shortcut.
struct ToolCommands: View {
  /// The focused window's tool commands, `nil` when no document is focused.
  let actions: ToolActions?

  var body: some View {
    Group {
      ForEach(DrawingTool.mainTools, id: \.self) { item($0) }
      Divider()
      Menu("Shapes") {
        ForEach(DrawingTool.shapeTools, id: \.self) { item($0) }
      }
      Menu("Geometry") {
        ForEach(DrawingTool.geometryTools, id: \.self) { item($0) }
      }
      Divider()
      ForEach(DrawingTool.selectionTools, id: \.self) { item($0) }
      item(.verticalSpace)
      Divider()
      Menu("Size") {
        ForEach(Array(QuickStyle.widths(for: styleTool).enumerated()), id: \.offset) {
          index, width in
          Toggle(
            LocalizedStringKey(ToolSizes.titles[index]),
            isOn: Binding(
              get: { actions?.pen.wrappedValue.width == width },
              set: { if $0 { actions?.pen.wrappedValue.width = width } }))
        }
      }
      if styleTool == .pen {
        Menu("Line Style") {
          ForEach(Pen.Dash.allCases, id: \.self) { dash in
            Toggle(
              isOn: Binding(
                get: { actions?.pen.wrappedValue.dash == dash },
                set: { isOn in
                  guard isOn else { return }
                  actions?.pen.wrappedValue.dash = dash
                  actions?.applyDash(dash)
                })
            ) { Text(dash.title) }
          }
        }
      }
      Divider()
      Toggle("Snap to Grid", isOn: defaultsBinding(SnappingDefaults.snapsToGridKey))
      Toggle("Snap to 15° Angles", isOn: defaultsBinding(SnappingDefaults.snapsAnglesKey))
      Divider()
      Button("Default Tool") { actions?.resetToDefault() }
        .shortcut(.defaultTool)
    }
    .disabled(actions == nil)
  }

  @AppStorage(SnappingDefaults.snapsToGridKey) private var snapsToGrid = false

  private var styleTool: DrawingTool { actions?.styleTool ?? .pen }
  @AppStorage(SnappingDefaults.snapsAnglesKey) private var snapsAngles = false

  private func defaultsBinding(_ key: String) -> Binding<Bool> {
    key == SnappingDefaults.snapsToGridKey ? $snapsToGrid : $snapsAngles
  }

  private func item(_ tool: DrawingTool) -> some View {
    // The set square is an overlay laid over the selected tool, as in Xournal++: its item
    // shows and hides it.
    Toggle(
      isOn: tool == .setSquare
        ? (actions?.showsSetSquare ?? .constant(false))
        : Binding(
          get: { actions?.tool.wrappedValue == tool },
          set: { if $0 { actions?.tool.wrappedValue = tool } })
    ) {
      Text(tool.title)
    }
    .shortcut(tool.command)
  }
}
