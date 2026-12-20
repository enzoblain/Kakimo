import KakimoKit
import SwiftUI

/// The View menu's page layout choices: one column, pairs, horizontal strip, or several columns.
struct LayoutCommands: View {
  /// The focused window's layout commands, `nil` when no document is focused.
  let actions: LayoutActions?

  /// The layout choices, with the column counts offered in the menu.
  private enum Choice: Hashable {
    case single, pairs, horizontal, columns(Int)

    var layout: PageLayout {
      switch self {
      case .single: .single
      case .pairs: .pairs
      case .horizontal: .horizontal
      case .columns(let n): .columns(n)
      }
    }
  }

  private var selection: Binding<Choice> {
    Binding(
      get: {
        switch actions?.layout ?? .single {
        case .single: .single
        case .pairs: .pairs
        case .horizontal: .horizontal
        case .columns(let n): .columns(n)
        }
      },
      set: { actions?.setLayout($0.layout) })
  }

  var body: some View {
    Picker("Page Layout", selection: selection) {
      Text("Single Column").tag(Choice.single)
      Text("Page Pairs").tag(Choice.pairs)
      Text("Horizontal Scrolling").tag(Choice.horizontal)
      ForEach(2...PageLayout.maximumColumns, id: \.self) { count in
        Text("\(count) Columns").tag(Choice.columns(count))
      }
    }
    .pickerStyle(.inline)
    .disabled(actions == nil)
  }
}
