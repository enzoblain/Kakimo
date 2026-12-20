import AppKit
import KakimoKit
import SwiftUI

/// The popover that styles text boxes: font, size, bold, italic, alignment and color. It restyles the
/// box being edited and sets the style of the next ones.
struct TextStyleControls: View {
  @Binding var style: TextBox

  /// The font families offered, the system's own list.
  private static let families = NSFontManager.shared.availableFontFamilies

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Picker("Font", selection: $style.fontName) {
        ForEach(Self.families, id: \.self) { Text($0).tag($0) }
      }
      LabeledContent("Size") {
        Stepper(value: $style.size, in: 6...200, step: 1) {
          Text("\(Int(style.size)) pt").monospacedDigit()
        }
      }
      HStack {
        Toggle("Bold", isOn: $style.isBold)
        Toggle("Italic", isOn: $style.isItalic)
      }
      Picker("Alignment", selection: $style.alignment) {
        Image(systemName: "text.alignleft").tag(TextBox.Alignment.left)
          .accessibilityLabel("Left")
        Image(systemName: "text.aligncenter").tag(TextBox.Alignment.center)
          .accessibilityLabel("Center")
        Image(systemName: "text.alignright").tag(TextBox.Alignment.right)
          .accessibilityLabel("Right")
        Image(systemName: "text.justify").tag(TextBox.Alignment.justified)
          .accessibilityLabel("Justified")
      }
      .pickerStyle(.segmented)
      ColorPicker("Color", selection: color, supportsOpacity: false)
      TextField("Link", text: link, prompt: Text("https://…"))
        .help("Opens when you ⌘-click the text")
    }
    .padding()
    .frame(width: 260)
  }

  /// The link as typed. It is stored once it is a valid address, and removed when emptied.
  @State private var typedLink = ""

  private var link: Binding<String> {
    Binding {
      typedLink.isEmpty ? (style.link ?? "") : typedLink
    } set: { text in
      typedLink = text
      style.link =
        text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : ObjectLink.normalized(text)
    }
  }

  private var color: Binding<Color> {
    Binding {
      Color(red: style.color[0], green: style.color[1], blue: style.color[2])
    } set: { color in
      guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
      style.color = [
        Double(rgb.redComponent), Double(rgb.greenComponent), Double(rgb.blueComponent), 1,
      ]
    }
  }
}
