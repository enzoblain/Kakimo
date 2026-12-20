import KakimoKit
import SwiftUI

extension ToolbarControl {
  /// The name shown in the customization sheet.
  var title: LocalizedStringKey {
    switch self {
    case .thumbnails: "Thumbnails"
    case .tools: "Tools"
    case .shapes: "Shapes"
    case .selection: "Selection"
    case .verticalSpace: "Vertical Space"
    case .geometry: "Geometry"
    case .style: "Style"
    case .defaultTool: "Default Tool"
    case .sidebar: "Outline and Search"
    case .layers: "Layers"
    case .pageLayout: "Page Layout"
    case .nightMode: "Night Mode"
    case .presentation: "Start Presentation"
    }
  }

  /// The SF Symbol shown beside the name.
  var systemImage: String {
    switch self {
    case .thumbnails: "rectangle.grid.1x2"
    case .tools: "pencil.tip"
    case .shapes: "square.on.circle"
    case .selection: "selection.pin.in.out"
    case .verticalSpace: "arrow.up.and.down.text.horizontal"
    case .geometry: "triangle"
    case .style: "paintpalette"
    case .defaultTool: "arrow.uturn.backward.circle"
    case .sidebar: "sidebar.leading"
    case .layers: "square.3.layers.3d"
    case .pageLayout: "rectangle.split.2x1"
    case .nightMode: "moon"
    case .presentation: "play.rectangle"
    }
  }
}

/// The toolbar commands of the focused document window, called by the View menu.
struct ToolbarActions {
  /// Opens the customization sheet.
  var customize: () -> Void
}

private struct ToolbarActionsKey: FocusedValueKey {
  typealias Value = ToolbarActions
}

extension FocusedValues {
  /// The focused window's toolbar commands, `nil` when no document is focused.
  var toolbarActions: ToolbarActions? {
    get { self[ToolbarActionsKey.self] }
    set { self[ToolbarActionsKey.self] = newValue }
  }
}

/// The sheet that chooses which toolbar controls are shown, in what order, and whether the
/// toolbox floats over the document.
struct ToolbarCustomizationSheet: View {
  @Bindable private var store = ToolbarLayoutStore.shared
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section {
          Toggle("Show Floating Toolbox", isOn: $store.layout.showsToolbox)
            .help("Float a palette of the main tools over the document; drag it where you like")
        }
        Section {
          List {
            ForEach(store.layout.controls, id: \.self) { control in
              HStack {
                Label(control.title, systemImage: control.systemImage)
                Spacer()
                Button("Hide", systemImage: "eye.slash") {
                  store.layout.setShown(control, false)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Hide \(Text(control.title))")
              }
            }
            .onMove { store.layout.move(from: $0, to: $1) }
          }
          .frame(minHeight: 180)
        } header: {
          Text("Shown in the Toolbar")
        } footer: {
          Text("Drag a control to change its place.")
        }
        if !store.layout.hiddenControls.isEmpty {
          Section("Hidden") {
            ForEach(store.layout.hiddenControls, id: \.self) { control in
              HStack {
                Label(control.title, systemImage: control.systemImage)
                Spacer()
                Button("Show", systemImage: "eye") {
                  store.layout.setShown(control, true)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Show \(Text(control.title))")
              }
            }
          }
        }
      }
      .formStyle(.grouped)
      HStack {
        Button("Restore Default Toolbar") { store.layout.resetControls() }
          .disabled(store.layout.controls == ToolbarControl.allCases)
        Spacer()
        Button("Done") { dismiss() }
          .keyboardShortcut(.defaultAction)
      }
      .padding()
    }
    .frame(width: 380, height: 500)
  }
}

/// A palette of the main tools that floats over the document and can be dragged anywhere.
struct FloatingToolbox: View {
  /// The tool the window draws with.
  @Binding var tool: DrawingTool
  /// Where the toolbox sits; saved when a drag ends.
  @Binding var placement: ToolboxPlacement
  /// The size of the area the toolbox floats in.
  let container: CGSize

  /// The tools offered, a short list of the ones used most.
  private static let tools: [(tool: DrawingTool, title: LocalizedStringKey, image: String)] = [
    (.pen, "Pen", "pencil.tip"),
    (.highlighter, "Highlighter", "highlighter"),
    (.partialEraser, "Eraser", "eraser"),
    (.strokeEraser, "Stroke Eraser", "eraser.line.dashed"),
    (.selectObject, "Select Object", "cursorarrow.click"),
    (.text, "Text", "textformat"),
    (.hand, "Hand", "hand.point.up"),
  ]

  @State private var size = CGSize(width: 44, height: 280)
  /// The placement while a drag is under way, `nil` otherwise.
  @State private var dragging: ToolboxPlacement?
  /// The top left corner when the drag began.
  @State private var dragOrigin: CGPoint?

  var body: some View {
    let shown = dragging ?? placement
    let origin = shown.origin(
      of: (size.width, size.height), in: (container.width, container.height))
    VStack(spacing: 4) {
      Image(systemName: "line.3.horizontal")
        .foregroundStyle(.secondary)
        .frame(width: 32, height: 16)
        .contentShape(Rectangle())
        .accessibilityLabel("Move Toolbox")
        .help("Drag to move the toolbox")
        .gesture(dragGesture)
      ForEach(Self.tools, id: \.image) { entry in
        Toggle(isOn: Binding(get: { tool == entry.tool }, set: { if $0 { tool = entry.tool } })) {
          Label(entry.title, systemImage: entry.image).labelStyle(.iconOnly)
        }
        .toggleStyle(.button)
        .buttonStyle(.borderless)
        .help(Text(entry.title))
      }
    }
    .padding(6)
    .glassEffect(.regular, in: .rect(cornerRadius: 12))
    .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
    .offset(x: origin.x, y: origin.y)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var dragGesture: some Gesture {
    DragGesture(coordinateSpace: .global)
      .onChanged { value in
        let start =
          dragOrigin
          ?? {
            let origin = placement.origin(
              of: (size.width, size.height), in: (container.width, container.height))
            return CGPoint(x: origin.x, y: origin.y)
          }()
        dragOrigin = start
        dragging = ToolboxPlacement.placement(
          origin: (start.x + value.translation.width, start.y + value.translation.height),
          size: (size.width, size.height), in: (container.width, container.height))
      }
      .onEnded { _ in
        if let dragging { placement = dragging }
        dragging = nil
        dragOrigin = nil
      }
  }
}
