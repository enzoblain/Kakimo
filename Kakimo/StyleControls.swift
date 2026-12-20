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
