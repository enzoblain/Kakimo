import KakimoKit
import SwiftUI

/// The `UserDefaults` keys of the display settings, shared by the windows and Settings.
enum DisplayDefaults {
  /// Whether pages are shown inverted for reading in the dark.
  static let nightMode = "displayNightMode"
  /// The calibrated screen points per physical inch, 0 until the user calibrates.
  static let screenPointsPerInch = "displayScreenPointsPerInch"
  /// The zoom a window opens at.
  static let openingZoom = "displayOpeningZoom"
  /// Whether the thumbnails and the outline sidebars sit on the right of the window.
  static let sidebarsOnRight = "displaySidebarsOnRight"
}

/// The zoom a document window opens at.
enum OpeningZoom: String, CaseIterable, Identifiable {
  case actualSize, fitWidth, fitPage

  var id: String { rawValue }

  /// The name shown in Settings.
  var title: LocalizedStringKey {
    switch self {
    case .actualSize: "Actual Size"
    case .fitWidth: "Fit Width"
    case .fitPage: "Fit Page"
    }
  }
}

/// The Display pane of Settings: night mode and real-scale calibration.
struct DisplaySettings: View {
  /// The physical length the calibration bar stands for, in millimetres.
  private let referenceMillimetres: Double = 100

  @AppStorage(DisplayDefaults.nightMode) private var nightMode = false
  @AppStorage(DisplayDefaults.openingZoom) private var openingZoom = OpeningZoom.actualSize
  @AppStorage(DisplayDefaults.sidebarsOnRight) private var sidebarsOnRight = false
  @AppStorage(DisplayDefaults.screenPointsPerInch) private var screenPointsPerInch: Double = 0
  /// The longest calibration bar, in screen points.
  private static let maxBarLength: Double = 800

  /// The bar length being adjusted, in screen points.
  @State private var barLength: Double = 0

  var body: some View {
    Form {
      Toggle("Night Mode", isOn: $nightMode)
      Text("Inverts the pages on screen. Printing and exporting are not affected.")
        .font(.caption).foregroundStyle(.secondary)

      Picker("Open Documents at", selection: $openingZoom) {
        ForEach(OpeningZoom.allCases) { Text($0.title).tag($0) }
      }

      Picker("Sidebar Position", selection: $sidebarsOnRight) {
        Text("Left").tag(false)
        Text("Right").tag(true)
      }

      Section("Real Scale") {
        Text("Hold a ruler to the screen and adjust the bar until it measures 10 cm.")
        Slider(value: $barLength, in: 200...Self.maxBarLength) { Text("Bar Length") }
        Rectangle().fill(.tint).frame(width: barLength, height: 8)
          .accessibilityLabel("Calibration bar, 10 centimetres")
        HStack {
          Button("Save Calibration") {
            screenPointsPerInch =
              RealScale.screenPointsPerInch(
                barLength: barLength, referenceMillimetres: referenceMillimetres) ?? 0
          }
          Button("Reset") {
            screenPointsPerInch = 0
            barLength = Self.defaultBarLength(referenceMillimetres)
          }
          .disabled(screenPointsPerInch == 0)
        }
        Text(
          screenPointsPerInch == 0
            ? "Not calibrated. Actual Size shows pages at 100 %, which is not their printed size."
            : "Calibrated. Actual Size shows pages at their printed size, with a ruler."
        )
        .font(.caption).foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    // Wide enough for the longest calibration bar plus the form's padding, so both ends show.
    .frame(width: Self.maxBarLength + 120)
    .onAppear {
      barLength =
        screenPointsPerInch > 0
        ? RealScale.length(
          millimetres: referenceMillimetres, atZoom: screenPointsPerInch / 72)
        : Self.defaultBarLength(referenceMillimetres)
    }
  }

  /// The bar length of an uncalibrated screen, where one point is 1/72 inch.
  private static func defaultBarLength(_ millimetres: Double) -> Double {
    RealScale.length(millimetres: millimetres, atZoom: 1)
  }
}

/// A horizontal ruler in centimetres, drawn at the zoom that shows pages at real size.
struct RealSizeRuler: View {
  /// The on-screen length of one centimetre, in points.
  let pointsPerCentimetre: Double

  var body: some View {
    Canvas { context, size in
      let count = Int(size.width / pointsPerCentimetre)
      for centimetre in 0...count {
        let x = Double(centimetre) * pointsPerCentimetre
        var tick = Path()
        tick.move(to: CGPoint(x: x, y: 0))
        tick.addLine(to: CGPoint(x: x, y: 12))
        context.stroke(tick, with: .color(.primary), lineWidth: 1)
        context.draw(
          Text("\(centimetre)").font(.caption2), at: CGPoint(x: x + 8, y: 20))
        for tenth in 1..<10 where x + Double(tenth) * pointsPerCentimetre / 10 < size.width {
          let mx = x + Double(tenth) * pointsPerCentimetre / 10
          var mark = Path()
          mark.move(to: CGPoint(x: mx, y: 0))
          mark.addLine(to: CGPoint(x: mx, y: tenth == 5 ? 8 : 4))
          context.stroke(mark, with: .color(.primary), lineWidth: 0.5)
        }
      }
    }
    .frame(height: 28)
    .background(.regularMaterial)
    .accessibilityLabel("Ruler in centimetres, at real size")
  }
}
