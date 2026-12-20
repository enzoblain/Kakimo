import AppKit
import KakimoKit
import SwiftUI

/// The popover that styles the selected tool's strokes: color, opacity, width, dashes and fill.
///
/// Only the controls the tool understands are shown: the highlighter and whiteout have a fixed
/// look apart from their color and width.
struct StyleControls: View {
  @Binding var pen: Pen
  /// The tool being styled.
  let tool: DrawingTool
  /// The ink the shape tools draw with, when a shape tool is selected.
  var usesShapeInk: Binding<DrawingTool>?
  /// Gives the selected strokes the line style just chosen.
  var applyDash: (Pen.Dash) -> Void = { _ in }
  /// Gives the selected strokes the fill just chosen.
  var applyFill: (Double) -> Void = { _ in }

  private var isEraser: Bool { tool.eraserMode != nil }
  private var hasColor: Bool { tool != .whiteout && !isEraser }
  private var isPen: Bool { tool == .pen }
  private var hasFill: Bool { tool == .pen || tool == .highlighter }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let ink = usesShapeInk {
        Picker("Ink", selection: ink) {
          Text("Pen").tag(DrawingTool.pen)
          Text("Highlighter").tag(DrawingTool.highlighter)
        }
        .pickerStyle(.segmented)
      }
      if hasColor {
        palette
        LabeledContent("Opacity") {
          Slider(value: $pen.opacity, in: 0.1...1)
            .frame(width: 140)
        }
      }
      LabeledContent(isEraser ? "Size" : "Width") {
        Slider(value: $pen.width, in: isEraser ? 1...60 : 0.25...40)
          .frame(width: 140)
      }
      presets
      if isPen {
        Picker("Line", selection: $pen.dash) {
          ForEach(Pen.Dash.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .onChange(of: pen.dash) { _, dash in applyDash(dash) }
      }
      if hasFill {
        LabeledContent("Fill") {
          Slider(value: $pen.fill, in: 0...1) { editing in
            if !editing { applyFill(pen.fill) }
          }
          .frame(width: 140)
        }
      }
    }
    .padding()
    .frame(width: 260)
  }

  /// The five preset sizes of the tool, as in Xournal++'s menus.
  private var presets: some View {
    HStack(spacing: 4) {
      ForEach(Array(QuickStyle.widths(for: tool).enumerated()), id: \.offset) { index, width in
        Button("\(width.formatted(.number.precision(.fractionLength(0...2))))") {
          pen.width = width
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help(Text(LocalizedStringKey(ToolSizes.titles[index])))
        .accessibilityLabel(Text(LocalizedStringKey(ToolSizes.titles[index])))
      }
    }
  }

  private var palette: some View {
    VStack(alignment: .leading, spacing: 8) {
      LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 6), count: 6), spacing: 6) {
        ForEach(PaletteStore.shared.entries) { entry in
          let swatch = entry.swatch
          Button {
            pen.color = [swatch.color[0], swatch.color[1], swatch.color[2], pen.opacity]
          } label: {
            Circle()
              .fill(Color(red: swatch.color[0], green: swatch.color[1], blue: swatch.color[2]))
              .overlay(Circle().strokeBorder(.secondary.opacity(0.5)))
              .frame(width: 20, height: 20)
          }
          .buttonStyle(.plain)
          .help(LocalizedStringKey(swatch.name))
          .accessibilityLabel(LocalizedStringKey(swatch.name))
        }
      }
      ColorPicker("Custom Color", selection: customColor, supportsOpacity: false)
    }
  }

  /// The pen's color as a SwiftUI color, keeping the pen's opacity when it changes.
  private var customColor: Binding<Color> {
    Binding {
      Color(red: pen.color[0], green: pen.color[1], blue: pen.color[2])
    } set: { color in
      guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
      pen.color = [
        Double(rgb.redComponent), Double(rgb.greenComponent), Double(rgb.blueComponent),
        pen.opacity,
      ]
    }
  }
}

extension Pen.Dash {
  /// The name shown in the toolbar.
  var title: LocalizedStringKey {
    switch self {
    case .solid: "Solid"
    case .dashed: "Dashed"
    case .dotted: "Dotted"
    case .dashDot: "Dash-Dot"
    }
  }
}

/// The toolbar's quick colors and widths, as in Xournal++'s toolbar.
enum QuickStyle {
  /// The colors offered in the toolbar, by palette name; the whole palette is in the Style
  /// popover.
  static let colorNames = ["Black", "Blue", "Red", "Green", "Yellow", "Orange", "Magenta"]

  /// The swatches of ``colorNames``.
  @MainActor static var swatches: [ColorPalette.Swatch] {
    let palette = PaletteStore.shared.swatches
    let named = colorNames.compactMap { name in palette.first { $0.name == name } }
    // A palette without the default names offers its first colors instead.
    return named.count == colorNames.count ? named : Array(palette.prefix(colorNames.count))
  }

  /// The five preset sizes of a tool, in points, thinnest first: Xournal++'s for the pen, the
  /// highlighter and the erasers, wider ones for the whiteout.
  ///
  /// - Parameter tool: The tool whose strokes or tip they size.
  /// - Returns: Five sizes.
  static func widths(for tool: DrawingTool) -> [Double] {
    switch tool.styleTool {
    case .highlighter: ToolSizes.highlighter
    case .whiteout: [3, 6, 12, 18, 30]
    case .partialEraser, .strokeEraser: ToolSizes.eraser
    default: ToolSizes.pen
    }
  }
}

/// A row of color swatches for the toolbar.
struct QuickColors: View {
  /// The color shown as chosen, `nil` when the selected tool has none.
  let selected: [Double]?
  /// Called with the color clicked.
  let choose: ([Double]) -> Void

  var body: some View {
    HStack(spacing: 4) {
      // By position: an edited palette may hold two swatches with the same name and color.
      ForEach(Array(QuickStyle.swatches.enumerated()), id: \.offset) { _, swatch in
        let isChosen =
          selected.map { Array($0.prefix(3)) == Array(swatch.color.prefix(3)) } ?? false
        Button {
          choose(swatch.color)
        } label: {
          Circle()
            .fill(Color(red: swatch.color[0], green: swatch.color[1], blue: swatch.color[2]))
            .overlay(Circle().strokeBorder(.secondary.opacity(0.5)))
            .padding(isChosen ? 2 : 0)
            .overlay {
              if isChosen { Circle().strokeBorder(.tint, lineWidth: 1.5) }
            }
            .frame(width: 18, height: 18)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(LocalizedStringKey(swatch.name))
        .accessibilityLabel(LocalizedStringKey(swatch.name))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
      }
    }
    .padding(.horizontal, 4)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Colors")
  }
}

/// Three line widths for the toolbar: fine, medium and thick.
struct QuickWidths: View {
  /// The fine, medium and thick widths, in points.
  let widths: [Double]
  /// The width shown as chosen, `nil` when the selected tool has none.
  let selected: Double?
  /// The names of the widths, in the same order.
  let titles: [String]
  /// Called with the width clicked.
  let choose: (Double) -> Void

  var body: some View {
    HStack(spacing: 2) {
      ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
        let isChosen = selected.map { abs($0 - width) < 0.001 } ?? false
        Toggle(isOn: Binding(get: { isChosen }, set: { _ in choose(width) })) {
          Label {
            Text(LocalizedStringKey(titles[index]))
          } icon: {
            Capsule()
              .frame(width: 16, height: CGFloat(1 + index * 2))
          }
          .labelStyle(.iconOnly)
          .frame(width: 22, height: 18)
        }
        .toggleStyle(.button)
        .buttonStyle(.borderless)
        .help(Text(LocalizedStringKey(titles[index])))
        .accessibilityLabel(Text(LocalizedStringKey(titles[index])))
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Widths")
  }
}
