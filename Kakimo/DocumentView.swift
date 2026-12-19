import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24

  /// The strokes drawn on the page, in drawing order.
  @State private var strokes: [Stroke] = []
  /// The latest input sample, shown by the debug overlay.
  @State private var lastSample: InputSample?

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      PageView(size: .a4, strokes: strokes, onSample: recordSample) { strokes.append($0) }
        .padding(margin)
    }
    .defaultScrollAnchor(.top)
    .background(Color(nsColor: .underPageBackgroundColor))
    #if DEBUG
      .overlay(alignment: .topTrailing) {
        InputDebugOverlay(sample: lastSample, strokeCount: strokes.count)
        .padding(margin)
      }
    #endif
  }

  private func recordSample(_ sample: InputSample) {
    // Only the debug overlay reads samples: release builds skip the per-event view update.
    #if DEBUG
      lastSample = sample
    #endif
  }
}

/// One page, drawn at 100 % zoom, that takes pen, mouse and trackpad input.
struct PageView: View {
  /// The page size.
  let size: PageSize
  /// The finished strokes to draw.
  var strokes: [Stroke] = []
  /// Called for every input sample of the stroke being drawn.
  var onSample: (InputSample) -> Void = { _ in }
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void = { _ in }

  var body: some View {
    Rectangle()
      // Paper stays white in dark mode, as on printed pages; night mode is task 6.4.
      .fill(.white)
      .frame(width: size.width, height: size.height)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .overlay {
        StrokeInput(strokes: strokes, onSample: onSample, onStroke: onStroke)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Page")
  }
}

#Preview {
  DocumentView()
}
