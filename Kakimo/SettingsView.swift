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
