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
        ForEach(ColorPalette.swatches, id: \.name) { swatch in
          Button(LocalizedStringKey(swatch.name)) { actions?.recolor(swatch.color) }
        }
      }
      Menu("Stroke Width") {
        ForEach(Self.widths, id: \.self) { width in
          Button("\(width.formatted()) pt") { actions?.setWidth(width) }
        }
      }
    }
    .disabled(!isEnabled)
  }
}
