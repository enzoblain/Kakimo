import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24

  /// The strokes drawn on the page, in drawing order.
  @State private var strokes: [Stroke] = []
  /// The selected tool.
  @State private var tool: DrawingTool = .pen
  /// The latest input sample, shown by the debug overlay.
  @State private var lastSample: InputSample?

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      PageView(
        size: .a4, strokes: strokes, tool: tool, onSample: recordSample,
        onStroke: { strokes.append($0) }, onErase: { strokes = $0 }
      )
      .padding(margin)
    }
    .toolbar {
      ToolbarItem {
        Picker("Tool", selection: $tool) {
          Label("Pen", systemImage: "pencil.tip").tag(DrawingTool.pen)
          Label("Eraser", systemImage: "eraser").tag(DrawingTool.partialEraser)
          Label("Stroke Eraser", systemImage: "eraser.line.dashed").tag(DrawingTool.strokeEraser)
        }
        .pickerStyle(.segmented)
        .help("Choose the pen or an eraser")
      }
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
  /// The selected tool.
  var tool: DrawingTool = .pen
  /// Called for every input sample of the stroke being drawn.
  var onSample: (InputSample) -> Void = { _ in }
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void = { _ in }
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }

  var body: some View {
    Rectangle()
      // Paper stays white in dark mode, as on printed pages; night mode is task 6.4.
      .fill(.white)
      .frame(width: size.width, height: size.height)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .overlay {
        StrokeInput(
          strokes: strokes, tool: tool, onSample: onSample, onStroke: onStroke, onErase: onErase)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Page")
  }
}

#Preview {
  DocumentView()
}
