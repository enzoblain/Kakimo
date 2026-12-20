import KakimoKit
import SwiftUI
import UniformTypeIdentifiers

/// The Palette pane: add, rename, recolor, reorder and remove colors, import and export GIMP
/// palettes.
struct PaletteSettingsView: View {
  @Bindable private var store = PaletteStore.shared
  @State private var failure: String?

  private static let gplType = UTType(filenameExtension: "gpl") ?? .plainText

  var body: some View {
    VStack(spacing: 0) {
      List {
        ForEach(store.swatches.indices, id: \.self) { index in
          HStack {
            ColorPicker("", selection: color(of: $store.swatches[index]), supportsOpacity: false)
              .labelsHidden()
            TextField("Name", text: name(of: $store.swatches[index]))
            Button("Remove", systemImage: "minus.circle") {
              store.swatches.remove(at: index)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(store.swatches.count <= 1)
          }
        }
        .onMove { store.swatches.move(fromOffsets: $0, toOffset: $1) }
      }
      HStack {
        Button("Add Color", systemImage: "plus") {
          store.swatches.append(
            .init(name: String(localized: "New Color"), color: [0.5, 0.5, 0.5, 1]))
        }
        Button("Import…") { importPalette() }
        Button("Export…") { exportPalette() }
        Spacer()
        Button("Reset") { store.swatches = ColorPalette.defaults }
          .disabled(store.swatches == ColorPalette.defaults)
      }
      .padding()
      Text("The first ten colors answer to the keys 1 to 9 and 0 while drawing.")
        .font(.caption).foregroundStyle(.secondary).padding([.horizontal, .bottom])
    }
    .alert(
      "Could Not Use the Palette", isPresented: .constant(failure != nil),
      presenting: failure
    ) { _ in
      Button("OK") { failure = nil }
    } message: {
      Text($0)
    }
  }

  private func color(of swatch: Binding<ColorPalette.Swatch>) -> Binding<Color> {
    Binding {
      let c = swatch.wrappedValue.color
      return Color(.sRGB, red: c[0], green: c[1], blue: c[2])
    } set: { new in
      guard let rgb = NSColor(new).usingColorSpace(.sRGB) else { return }
      swatch.wrappedValue = .init(
        name: swatch.wrappedValue.name,
        color: [Double(rgb.redComponent), Double(rgb.greenComponent), Double(rgb.blueComponent), 1])
    }
  }

  private func name(of swatch: Binding<ColorPalette.Swatch>) -> Binding<String> {
    Binding {
      swatch.wrappedValue.name
    } set: {
      swatch.wrappedValue = .init(name: $0, color: swatch.wrappedValue.color)
    }
  }

  private func importPalette() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [Self.gplType, .plainText]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let text = try? String(contentsOf: url, encoding: .utf8),
      let swatches = ColorPalette.parseGPL(text)
    else {
      failure = String(localized: "The file is not a GIMP palette with at least one color.")
      return
    }
    store.swatches = swatches
  }

  private func exportPalette() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [Self.gplType]
    panel.nameFieldStringValue = "Kakimo.gpl"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try ColorPalette.gpl(store.swatches).write(to: url, atomically: true, encoding: .utf8)
    } catch {
      failure = error.localizedDescription
    }
  }
}

/// The General pane: opening, pages, scrolling and night mode colors.
struct GeneralSettingsView: View {
  @Bindable private var store = GeneralSettingsStore.shared

  var body: some View {
    Form {
      Section("Documents") {
        Toggle("Reopen the last document at launch", isOn: $store.settings.reopensLastDocument)
        Toggle("Add a page when drawing on the last one", isOn: $store.settings.autoAddsLastPage)
      }
      Section("Scrolling") {
        LabeledContent("Extra Space Around Pages") {
          Slider(value: $store.settings.extraScroll, in: GeneralSettings.extraScrollRange)
            .frame(width: 160)
        }
      }
      Section {
        ColorPicker("Paper", selection: color(\.nightPaper), supportsOpacity: false)
        ColorPicker("Ink", selection: color(\.nightInk), supportsOpacity: false)
        Button("Reset Colors") {
          store.settings.nightPaper = GeneralSettings().nightPaper
          store.settings.nightInk = GeneralSettings().nightInk
        }
      } header: {
        Text("Night Mode Colors")
      } footer: {
        Text("Night mode inverts the pages, then tints white ink and black paper with these.")
      }
    }
    .formStyle(.grouped)
  }

  private func color(_ keyPath: WritableKeyPath<GeneralSettings, [Double]>) -> Binding<Color> {
    Binding {
      let c = store.settings[keyPath: keyPath]
      return Color(.sRGB, red: c[0], green: c[1], blue: c[2])
    } set: { new in
      guard let rgb = NSColor(new).usingColorSpace(.sRGB) else { return }
      store.settings[keyPath: keyPath] = [
        Double(rgb.redComponent), Double(rgb.greenComponent), Double(rgb.blueComponent), 1,
      ]
    }
  }
}
