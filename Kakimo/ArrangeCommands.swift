import KakimoKit
import SwiftUI

/// The selection commands of the focused document window, called by the Edit and Arrange menus.
struct SelectionActions {
  /// Whether the current page has anything selected: strokes or objects.
  var hasSelection: Bool
  /// Whether strokes are selected, which the Arrange menu orders, recolors and resizes.
  var hasStrokeSelection: Bool
  var duplicate: () -> Void
  var reorder: (ZOrderMove) -> Void
  /// Moves the selected strokes to the nearest visible layer above (`true`) or below.
  var moveToLayer: (Bool) -> Void
  var recolor: ([Double]) -> Void
  var setWidth: (Double) -> Void
  var setDash: (Pen.Dash) -> Void
  var setFill: (Double) -> Void
}

private struct SelectionActionsKey: FocusedValueKey {
  typealias Value = SelectionActions
}

extension FocusedValues {
  /// The focused window's selection commands, `nil` when no document is focused.
  var selectionActions: SelectionActions? {
    get { self[SelectionActionsKey.self] }
    set { self[SelectionActionsKey.self] = newValue }
  }
}

/// The Arrange menu: drawing order, color and stroke width of the selected strokes.
struct ArrangeCommands: View {
  /// The focused window's selection commands, `nil` when no document is focused.
  let actions: SelectionActions?

  /// The stroke widths offered, in points.
  private static let widths: [Double] = [0.5, 1, 2, 4, 8, 16]

  /// The fill opacities offered; 0 removes the fill.
  private static let fills: [Double] = [0, 0.25, 0.5, 0.75, 1]

  private var isEnabled: Bool { actions?.hasStrokeSelection ?? false }

  var body: some View {
    Group {
      // Keynote's default shortcuts, since ⌘[ is Go > Back, as in Preview and Safari.
      Button("Bring to Front") { actions?.reorder(.toFront) }
        .shortcut(.bringToFront)
      Button("Bring Forward") { actions?.reorder(.forward) }
        .shortcut(.bringForward)
      Button("Send Backward") { actions?.reorder(.backward) }
        .shortcut(.sendBackward)
      Button("Send to Back") { actions?.reorder(.toBack) }
        .shortcut(.sendToBack)
      Divider()
      Button("Move to Layer Above") { actions?.moveToLayer(true) }
      Button("Move to Layer Below") { actions?.moveToLayer(false) }
      Divider()
      Menu("Color") {
        ForEach(PaletteStore.shared.swatches, id: \.self) { swatch in
          Button(LocalizedStringKey(swatch.name)) { actions?.recolor(swatch.color) }
        }
      }
      Menu("Stroke Width") {
        ForEach(Self.widths, id: \.self) { width in
          Button("\(width.formatted()) pt") { actions?.setWidth(width) }
        }
      }
      Menu("Line Style") {
        ForEach(Pen.Dash.allCases, id: \.self) { dash in
          Button(dash.title) { actions?.setDash(dash) }
        }
      }
      Menu("Fill") {
        ForEach(Self.fills, id: \.self) { fill in
          Button(fill == 0 ? "No Fill" : "\(Int(fill * 100)) %") { actions?.setFill(fill) }
        }
      }
    }
    .disabled(!isEnabled)
  }
}
