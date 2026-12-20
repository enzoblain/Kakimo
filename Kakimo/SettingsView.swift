import KakimoKit
import SwiftUI

/// The Settings window.
struct SettingsView: View {
  var body: some View {
    TabView {
      InputSettingsView()
        .tabItem { Label("Input", systemImage: "pencil.tip") }
      ShortcutSettingsView()
        .tabItem { Label("Shortcuts", systemImage: "command") }
    }
    .frame(width: 460, height: 520)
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
        picker("Eraser End", for: .eraserTip)
      }
      Section("Mouse") {
        picker("Right Button", for: .mouseRight)
        picker("Middle Button", for: .mouseMiddle)
      }
    }
    .formStyle(.grouped)
  }

  private func picker(_ title: LocalizedStringKey, for button: InputButton) -> some View {
    Picker(
      title,
      selection: Binding(
        get: { store.settings.assignment(for: button) },
        set: { store.settings.setAssignment($0, for: button) })
    ) {
      ForEach(ToolAssignment.allCases, id: \.self) { assignment in
        Text(assignment.title).tag(assignment)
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
