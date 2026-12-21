import KakimoKit
import SwiftUI

/// The Settings window.
struct SettingsView: View {
  /// The pane shown, remembered so Help ▸ Keyboard Shortcuts can open the Shortcuts pane.
  @AppStorage(SettingsPane.key) private var pane = SettingsPane.input

  var body: some View {
    // Each pane sets its own size: the Display pane is as wide as its longest calibration bar.
    TabView(selection: $pane) {
      InputSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Input", systemImage: "pencil.tip") }
        .tag(SettingsPane.input)
      DrawingSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Drawing", systemImage: "pencil.and.scribble") }
        .tag(SettingsPane.drawing)
      PaletteSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Palette", systemImage: "paintpalette") }
        .tag(SettingsPane.palette)
      GeneralSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("General", systemImage: "gearshape") }
        .tag(SettingsPane.general)
      ShortcutSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Shortcuts", systemImage: "command") }
        .tag(SettingsPane.shortcuts)
      DisplaySettings()
        .tabItem { Label("Display", systemImage: "display") }
        .tag(SettingsPane.display)
    }
  }
}

/// The panes of the Settings window.
enum SettingsPane: String {
  case input, drawing, palette, general, shortcuts, display

  /// The `UserDefaults` key of the pane shown.
  static let key = "settingsPane"
}

/// The Help menu: Xournal++'s help is a web manual; Kakimo's reference is its shortcut list.
struct HelpCommands: View {
  @Environment(\.openSettings) private var openSettings
  @AppStorage(SettingsPane.key) private var pane = SettingsPane.input

  var body: some View {
    Button("Keyboard Shortcuts") {
      pane = .shortcuts
      openSettings()
    }
  }
}

/// The Input pane: palm rejection and what each button does.
struct InputSettingsView: View {
  @Bindable private var store = InputSettingsStore.shared

  var body: some View {
    Form {
      Section {
        Toggle(
          "Ignore trackpad and mouse while the pen is near", isOn: $store.settings.palmRejection
        )
        .help("Stops a resting palm from drawing while you write with a stylus")
      } header: {
        Text("Palm Rejection")
      }
      Section("Stylus") {
        picker("Button 1", for: .stylusButton1)
        picker("Button 2", for: .stylusButton2)
        // The eraser end never draws: "selected" means the eraser chosen in the toolbar.
        picker("Eraser End", for: .eraserTip, selectedTitle: "Selected Eraser")
      }
      Section("Mouse") {
        picker("Right Button", for: .mouseRight)
        picker("Middle Button", for: .mouseMiddle)
        picker("Button 4", for: .mouse4)
        picker("Button 5", for: .mouse5)
      }
      Section {
        Stepper(
          "Ignored first events: \(store.settings.ignoredLeadingEvents)",
          value: $store.settings.ignoredLeadingEvents, in: 0...10)
      } header: {
        Text("Pen Workaround")
      } footer: {
        Text(
          "Drops the first drag events of each pen stroke, for tablets that report a stray point")
      }
    }
    .formStyle(.grouped)
  }

  private func picker(
    _ title: LocalizedStringKey, for button: InputButton,
    selectedTitle: LocalizedStringKey = "Selected Tool"
  ) -> some View {
    Picker(
      title,
      selection: Binding(
        get: { store.settings.assignment(for: button) },
        set: { store.settings.setAssignment($0, for: button) })
    ) {
      ForEach(ToolAssignment.allCases, id: \.self) { assignment in
        Text(assignment == .selected ? selectedTitle : assignment.title).tag(assignment)
      }
    }
  }
}

/// The Drawing pane: pressure, stabilizer, accidental strokes, cursor, default tool and
/// snapping.
struct DrawingSettingsView: View {
  @Bindable private var store = DrawingSettingsStore.shared
  @AppStorage(SnappingDefaults.gridToleranceKey) private var gridTolerance =
    Snapping.defaultGridTolerance
  @AppStorage(SnappingDefaults.angleToleranceKey) private var angleTolerance =
    Snapping.defaultAngleTolerance
  @AppStorage(SnappingDefaults.snapsRecognizedShapesKey) private var snapsRecognizedShapes = false

  /// The color of the laser variant being edited.
  private var laserColor: Binding<Color> {
    let isPen = store.laser.variant == .pen
    return Binding(
      get: {
        let c = isPen ? store.laser.penColor : store.laser.highlighterColor
        return Color(.sRGB, red: c[0], green: c[1], blue: c[2], opacity: c[3])
      },
      set: {
        guard let c = NSColor($0).usingColorSpace(.sRGB) else { return }
        let components = [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent].map {
          Double($0)
        }
        if isPen {
          store.laser.penColor = components
        } else {
          store.laser.highlighterColor = components
        }
      })
  }

  /// The size step of the laser variant being edited.
  private var laserSize: Binding<Int> {
    Binding(
      get: { store.laser.sizeIndex[store.laser.variant] ?? 2 },
      set: { store.laser.sizeIndex[store.laser.variant] = $0 })
  }

  var body: some View {
    Form {
      Section("Pressure") {
        Toggle("Line width follows pressure", isOn: $store.settings.pressureSensitivity)
        LabeledContent("Minimum Pressure") {
          Slider(value: $store.settings.minimumPressure, in: 0...0.5)
            .frame(width: 160)
        }
        LabeledContent("Pressure Multiplier") {
          Slider(value: $store.settings.pressureMultiplier, in: 0.25...3)
            .frame(width: 160)
        }
      }
      Section("Stabilizer") {
        Picker("Averaging", selection: $store.settings.smoothing) {
          Text("None").tag(DrawingSettings.Smoothing.none)
          Text("Arithmetic").tag(DrawingSettings.Smoothing.average)
          Text("Weighted toward the newest points").tag(DrawingSettings.Smoothing.gaussian)
        }
        Stepper(
          "Points averaged: \(store.settings.smoothingBuffer)",
          value: $store.settings.smoothingBuffer, in: 2...20
        )
        .disabled(store.settings.smoothing == .none)
        LabeledContent("Dead Zone") {
          Slider(value: $store.settings.deadzone, in: 0...6)
            .frame(width: 160)
        }
        .help("Ignores points closer than this to the last one, which removes hand tremor")
      }
      Section("Accidental Strokes") {
        Toggle("Ignore short, quick strokes", isOn: $store.settings.filtersShortStrokes)
        LabeledContent("Longest Ignored Stroke") {
          Slider(value: $store.settings.filterLength, in: 0...12)
            .frame(width: 160)
        }
        .disabled(!store.settings.filtersShortStrokes)
        LabeledContent("Longest Ignored Time") {
          Slider(value: $store.settings.filterDuration, in: 0...0.5)
            .frame(width: 160)
        }
        .disabled(!store.settings.filtersShortStrokes)
      }
      Section("Tools") {
        Toggle("Keep line width when resizing", isOn: $store.settings.preservesLineWidth)
        Picker("Pointer", selection: $store.settings.cursor) {
          Text("Dot or Circle").tag(DrawingSettings.CursorStyle.dot)
          Text("Arrow").tag(DrawingSettings.CursorStyle.arrow)
          Text("Hidden").tag(DrawingSettings.CursorStyle.hidden)
        }
        Picker("Default Tool", selection: $store.settings.defaultTool) {
          Text("Pen").tag(DrawingSettings.DefaultTool.pen)
          Text("Highlighter").tag(DrawingSettings.DefaultTool.highlighter)
          Text("Eraser").tag(DrawingSettings.DefaultTool.partialEraser)
          Text("Stroke Eraser").tag(DrawingSettings.DefaultTool.strokeEraser)
        }
      }
      Section("Laser Pointer") {
        Picker("Style", selection: $store.laser.variant) {
          Text("Pen").tag(LaserSettings.Variant.pen)
          Text("Highlighter").tag(LaserSettings.Variant.highlighter)
        }
        ColorPicker("Color", selection: laserColor, supportsOpacity: true)
        Picker("Size", selection: laserSize) {
          ForEach(Array(ToolSizes.titles.enumerated()), id: \.offset) { index, title in
            Text(LocalizedStringKey(title)).tag(index)
          }
        }
        LabeledContent("Fade-out Time") {
          Slider(value: $store.laser.fadeDuration, in: LaserSettings.fadeRange)
            .frame(width: 160)
        }
      }
      Section("Snapping") {
        LabeledContent("Grid Tolerance") {
          Slider(value: $gridTolerance, in: 0.1...1)
            .frame(width: 160)
        }
        .help(
          "How close to a grid line a point must be to snap to it; at the maximum it always snaps")
        LabeledContent("Rotation Tolerance") {
          Slider(value: $angleTolerance, in: 0.1...1)
            .frame(width: 160)
        }
        .help("How close to a 15° step a line must be to snap to it, when angle snapping is on")
        Toggle("Snap recognized shapes to the grid", isOn: $snapsRecognizedShapes)
      }
    }
    .formStyle(.grouped)
  }
}

extension ToolAssignment {
  /// The name shown in the Settings pickers.
  var title: LocalizedStringKey {
    switch self {
    case .selected: "Selected Tool"
    case .pen: "Pen"
    case .partialEraser: "Eraser"
    case .strokeEraser: "Stroke Eraser"
    case .highlighter: "Highlighter"
    case .whiteout: "Whiteout"
    case .laser: "Laser Pointer"
    case .selectRectangle: "Select Rectangle"
    case .text: "Text"
    case .hand: "Hand"
    case .none: "Do Nothing"
    }
  }
}

#Preview {
  SettingsView()
}
