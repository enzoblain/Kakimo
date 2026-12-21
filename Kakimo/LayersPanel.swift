import KakimoKit
import SwiftUI

/// The layers of one page: pick the active layer, show or hide, rename, add and merge.
struct LayersPanel: View {
  /// The page whose layers are listed.
  let page: Page

  /// The layer being renamed, `nil` when none is.
  @State private var renaming: Layer.ID?
  /// The name being typed.
  @State private var draft = ""

  var body: some View {
    VStack(spacing: 0) {
      List(
        // The top layer first, as in the stack it represents. The outline, not the layers, so
        // drawing a stroke does not rebuild the list.
        page.layerOutline.reversed(),
        selection: Binding(
          get: { page.activeLayerID },
          set: { if let id = $0 { page.setActiveLayer(id) } })
      ) { layer in
        row(for: layer)
          .tag(layer.id)
          .contextMenu {
            Button("Rename") { beginRename(layer) }
            Button("Duplicate Layer") { page.duplicateLayer(layer.id) }
            Button("Move Layer Up") { page.moveLayer(layer.id, up: true) }
              .disabled(layer.id == page.layerOutline.last?.id)
            Button("Move Layer Down") { page.moveLayer(layer.id, up: false) }
              .disabled(layer.id == page.layerOutline[0].id)
            Button("Merge Down") { page.mergeLayerDown(layer.id) }
              .disabled(layer.id == page.layerOutline[0].id)
            Divider()
            Button("Delete Layer") { page.removeLayer(layer.id) }
              .disabled(page.layerOutline.count < 2)
          }
      }
      .onDeleteCommand { page.removeLayer(page.activeLayerID) }
      Divider()
      backgroundRow
      Divider()
      HStack {
        Button("Add Layer", systemImage: "plus") { page.addLayer() }
          .help("Add a layer above the active one")
        Button("Delete Layer", systemImage: "minus") { page.removeLayer(page.activeLayerID) }
          .disabled(page.layerOutline.count < 2)
          .help("Delete the active layer")
        Button("Duplicate Layer", systemImage: "plus.square.on.square") {
          page.duplicateLayer(page.activeLayerID)
        }
        .help("Copy the active layer above itself")
        Button("Move Layer Up", systemImage: "arrow.up") {
          page.moveLayer(page.activeLayerID, up: true)
        }
        .disabled(page.activeLayerID == page.layerOutline.last?.id)
        Button("Move Layer Down", systemImage: "arrow.down") {
          page.moveLayer(page.activeLayerID, up: false)
        }
        .disabled(page.activeLayerID == page.layerOutline[0].id)
        Button("Merge Down", systemImage: "arrow.down.to.line") {
          page.mergeLayerDown(page.activeLayerID)
        }
        .disabled(page.activeLayerID == page.layerOutline[0].id)
        .help("Merge the active layer into the one below")
        Spacer()
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .padding(8)
    }
  }

  /// The Background pseudo-layer: the paper and the PDF page under every layer, which can be
  /// hidden but not renamed, moved or deleted.
  private var backgroundRow: some View {
    HStack {
      Button(
        page.background.isHidden ? "Show Background" : "Hide Background",
        systemImage: page.background.isHidden ? "eye.slash" : "eye"
      ) {
        var paper = page.background
        paper.isHidden.toggle()
        page.setBackground(paper)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      Text("Background")
        .foregroundStyle(page.background.isHidden ? .secondary : .primary)
      Spacer()
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
  }

  private func row(for layer: LayerOutline) -> some View {
    HStack {
      Button(
        layer.isVisible ? "Hide Layer" : "Show Layer",
        systemImage: layer.isVisible ? "eye" : "eye.slash"
      ) {
        page.setLayerVisible(!layer.isVisible, for: layer.id)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      if renaming == layer.id {
        TextField("Name", text: $draft)
          .onSubmit { commitRename(layer) }
          .onExitCommand { renaming = nil }
      } else {
        Text(layer.name)
          .foregroundStyle(layer.isVisible ? .primary : .secondary)
          .onTapGesture(count: 2) { beginRename(layer) }
      }
      Spacer()
    }
  }

  private func beginRename(_ layer: LayerOutline) {
    draft = layer.name
    renaming = layer.id
  }

  private func commitRename(_ layer: LayerOutline) {
    page.renameLayer(draft, for: layer.id)
    renaming = nil
  }
}
