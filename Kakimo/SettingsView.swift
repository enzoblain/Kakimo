import KakimoKit
import SwiftUI

/// The Settings window.
struct SettingsView: View {
  var body: some View {
    // Each pane sets its own size: the Display pane is as wide as its longest calibration bar.
    TabView {
      InputSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Input", systemImage: "pencil.tip") }
      DrawingSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Drawing", systemImage: "pencil.and.scribble") }
      ShortcutSettingsView()
        .frame(width: 460, height: 520)
        .tabItem { Label("Shortcuts", systemImage: "command") }
      DisplaySettings()
        .tabItem { Label("Display", systemImage: "display") }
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
    case .none: "Do Nothing"
    }
  }
}

#Preview {
  SettingsView()
}
