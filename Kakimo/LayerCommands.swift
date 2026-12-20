import KakimoKit
import SwiftUI

/// The Layer menu: add, delete, duplicate, reorder, merge, show or hide, and pick the active
/// layer of the current page.
struct LayerCommands: View {
  /// The focused window's layer commands, `nil` when no document is focused.
  let actions: LayerActions?

  var body: some View {
    Button("Add Layer") { actions?.add() }
      .shortcut(.addLayer)
      .disabled(actions == nil)
    Button("Add Layer Below") { actions?.addBelow() }
      .disabled(actions == nil)
    Button("Duplicate Layer") { actions?.duplicate() }
      .disabled(actions == nil)
    Button("Delete Layer") { actions?.delete() }
      .shortcut(.deleteLayer)
      .disabled((actions?.layers.count ?? 0) < 2)
    Divider()
    Button("Move Layer Up") { actions?.moveUp() }
      .disabled(actions.map { $0.activeIndex >= $0.layers.count - 1 } ?? true)
    Button("Move Layer Down") { actions?.moveDown() }
      .disabled(actions.map { $0.activeIndex <= 0 } ?? true)
    Button("Merge Layer Down") { actions?.mergeDown() }
      .shortcut(.mergeLayerDown)
      .disabled(actions.map { $0.activeIndex <= 0 } ?? true)
    Button("Rename Layer…") { actions?.rename() }
      .shortcut(.renameLayer)
      .disabled(actions == nil)
    Divider()
    Button("Show All Layers") { actions?.showAll() }
      .disabled(actions == nil)
    Button("Hide All Layers") { actions?.hideAll() }
      .disabled(actions == nil)
    Divider()
    Button("Next Layer") { actions?.next() }
      .shortcut(.nextLayer)
      .disabled(actions.map { $0.activeIndex >= $0.layers.count - 1 } ?? true)
    Button("Previous Layer") { actions?.previous() }
      .shortcut(.previousLayer)
      .disabled(actions.map { $0.activeIndex <= 0 } ?? true)
    Button("Top Layer") { actions?.top() }
      .disabled(actions.map { $0.activeIndex >= $0.layers.count - 1 } ?? true)
    Divider()
    Picker(
      "Active Layer",
      selection: Binding(
        get: { actions?.activeID ?? Layer.ID() },
        set: { actions?.activate($0) })
    ) {
      // The top layer first, as in the layers panel.
      ForEach((actions?.layers ?? []).reversed()) { Text($0.name).tag($0.id) }
    }
    .pickerStyle(.inline)
    .disabled(actions == nil)
  }
}
