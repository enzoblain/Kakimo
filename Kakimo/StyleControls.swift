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

  private var hasColor: Bool { tool != .whiteout }
  private var isPen: Bool { tool == .pen }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if hasColor {
        palette
        LabeledContent("Opacity") {
          Slider(value: $pen.opacity, in: 0.1...1)
            .frame(width: 140)
        }
      }
      LabeledContent("Width") {
        Slider(value: $pen.width, in: 0.5...24)
          .frame(width: 140)
      }
      if isPen {
        Picker("Line", selection: $pen.dash) {
          ForEach(Pen.Dash.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        LabeledContent("Fill") {
          Slider(value: $pen.fill, in: 0...1)
            .frame(width: 140)
        }
      }
    }
    .padding()
    .frame(width: 260)
  }

  private var palette: some View {
    VStack(alignment: .leading, spacing: 8) {
      LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 6), count: 6), spacing: 6) {
        ForEach(ColorPalette.swatches, id: \.name) { swatch in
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
  static var swatches: [ColorPalette.Swatch] {
    colorNames.compactMap { name in ColorPalette.swatches.first { $0.name == name } }
  }

  /// The fine, medium and thick widths of a tool, in points: Xournal++'s pen sizes for the pen
  /// and the shapes, wider ones for the highlighter and the whiteout.
  ///
  /// - Parameter tool: The tool whose strokes they size.
  /// - Returns: Three widths, thinnest first.
  static func widths(for tool: DrawingTool) -> [Double] {
    switch tool.styleTool {
    case .highlighter: [5, 10, 20]
    case .whiteout: [6, 12, 24]
    default: [0.85, 1.41, 2.26]
    }
  }

  /// The names of the three widths.
  static var widthTitles: [LocalizedStringKey] { ["Fine", "Medium", "Thick"] }
}

/// A row of color swatches for the toolbar.
struct QuickColors: View {
  /// The color shown as chosen, `nil` when the selected tool has none.
  let selected: [Double]?
  /// Called with the color clicked.
  let choose: ([Double]) -> Void

  var body: some View {
    HStack(spacing: 4) {
      ForEach(QuickStyle.swatches, id: \.name) { swatch in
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
  /// Called with the width clicked.
  let choose: (Double) -> Void

  var body: some View {
    HStack(spacing: 2) {
      ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
        let isChosen = selected.map { abs($0 - width) < 0.001 } ?? false
        Toggle(isOn: Binding(get: { isChosen }, set: { _ in choose(width) })) {
          Label {
            Text(QuickStyle.widthTitles[index])
          } icon: {
            Capsule()
              .frame(width: 16, height: CGFloat(2 + index * 2))
          }
          .labelStyle(.iconOnly)
          .frame(width: 22, height: 18)
        }
        .toggleStyle(.button)
        .buttonStyle(.borderless)
        .help(Text(QuickStyle.widthTitles[index]))
        .accessibilityLabel(Text(QuickStyle.widthTitles[index]))
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Widths")
  }
}
