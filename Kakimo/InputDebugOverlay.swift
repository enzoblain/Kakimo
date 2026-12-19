import KakimoKit
import SwiftUI

#if DEBUG
  /// A debug readout of the latest input sample: device, pressure, tilt and point count.
  ///
  /// Shown in debug builds only, to check that a tablet's pressure and tilt, or a trackpad's
  /// force, reach the stroke model before the renderer draws with them.
  struct InputDebugOverlay: View {
    /// The latest sample, `nil` before the first stroke.
    let sample: InputSample?
    /// The number of finished strokes on the page.
    let strokeCount: Int

    private let tiltFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2))

    var body: some View {
      VStack(alignment: .leading, spacing: 6) {
        Text("Input").font(.headline)
        if let sample {
          LabeledContent("Device", value: deviceName(sample.device))
          LabeledContent(
            "Pressure", value: sample.point.pressure, format: .percent.precision(.fractionLength(0))
          )
          ProgressView(value: sample.point.pressure)
            .accessibilityLabel("Pressure")
          LabeledContent("Tilt") {
            Text(
              "\(sample.point.tiltX, format: tiltFormat), \(sample.point.tiltY, format: tiltFormat)"
            )
          }
          LabeledContent("Points", value: sample.pointCount, format: .number)
        } else {
          Text("Draw on the page to see pressure.")
            .foregroundStyle(.secondary)
        }
        LabeledContent("Strokes", value: strokeCount, format: .number)
      }
      .font(.callout.monospacedDigit())
      .frame(width: 200, alignment: .leading)
      .padding(12)
      .glassEffect(in: .rect(cornerRadius: 12))
    }

    private func deviceName(_ device: InputDevice) -> String {
      switch device {
      case .pointer: "Mouse or Trackpad"
      case .pen: "Pen"
      case .eraser: "Eraser"
      }
    }
  }

  #Preview {
    InputDebugOverlay(
      sample: InputSample(
        device: .pen,
        point: StrokePoint(x: 0, y: 0, pressure: 0.6, tiltX: 0.2, tiltY: -0.1),
        pointCount: 42
      ),
      strokeCount: 3
    )
    .padding()
  }
#endif
