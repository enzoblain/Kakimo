import KakimoKit
import SwiftUI

/// The View menu's page layout choices: one column, pairs, horizontal strip, or several columns.
struct LayoutCommands: View {
  /// The focused window's layout commands, `nil` when no document is focused.
  let actions: LayoutActions?

  /// The layout choices, with the column counts offered in the menu.
  private enum Choice: Hashable {
    case single, pairs, horizontal, columns(Int), rows(Int)

    var layout: PageLayout {
      switch self {
      case .single: .single
      case .pairs: .pairs
      case .horizontal: .horizontal
      case .columns(let n): .columns(n)
      case .rows(let n): .rows(n)
      }
    }
  }

  private var arrangement: PageArrangement { actions?.arrangement ?? PageArrangement() }

  private func update(_ change: (inout PageArrangement) -> Void) {
    var new = arrangement
    change(&new)
    actions?.set(new)
  }

  private var selection: Binding<Choice> {
    Binding(
      get: {
        switch arrangement.layout {
        case .single: .single
        case .pairs: .pairs
        case .horizontal: .horizontal
        case .columns(let n): .columns(n)
        case .rows(let n): .rows(n)
        }
      },
      set: { choice in update { $0.layout = choice.layout } })
  }

  var body: some View {
    Picker("Page Layout", selection: selection) {
      Text("Single Column").tag(Choice.single)
      Text("Page Pairs").tag(Choice.pairs)
      Text("Horizontal Scrolling").tag(Choice.horizontal)
      ForEach(2...PageLayout.maximumColumns, id: \.self) { count in
        Text("\(count) Columns").tag(Choice.columns(count))
      }
      ForEach(2...PageLayout.maximumColumns, id: \.self) { count in
        Text("\(count) Rows").tag(Choice.rows(count))
      }
    }
    .pickerStyle(.inline)
    .disabled(actions == nil)
    Divider()
    Toggle(
      "Cover Page Alone",
      isOn: Binding(
        get: { arrangement.firstPageOffset > 0 },
        set: { on in update { $0.firstPageOffset = on ? 1 : 0 } })
    )
    .disabled(actions == nil)
    Toggle(
      "Right to Left",
      isOn: Binding(get: { arrangement.rightToLeft }, set: { on in update { $0.rightToLeft = on } })
    )
    .disabled(actions == nil)
    Toggle(
      "Bottom to Top",
      isOn: Binding(get: { arrangement.bottomToTop }, set: { on in update { $0.bottomToTop = on } })
    )
    .disabled(actions == nil)
  }
}
