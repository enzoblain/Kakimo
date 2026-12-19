import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24

  /// The page's strokes and their undo history.
  @State private var page = Page()
  /// The window's undo manager, which the Edit menu's Undo and Redo drive.
  @Environment(\.undoManager) private var undoManager
  /// The selected tool.
  @State private var tool: DrawingTool = .pen
  /// The latest input sample, shown by the debug overlay.
  @State private var lastSample: InputSample?

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      PageView(
        size: .a4, strokes: page.strokes, tool: tool, onSample: recordSample,
        onStroke: { page.add($0) }, onEraseStart: { page.beginErasure() },
        onErase: { page.erase(leaving: $0) }, onEraseEnd: { page.endErasure() }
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
    .onAppear { page.undoManager = undoManager }
    .onChange(of: undoManager) { page.undoManager = undoManager }
    .background(Color(nsColor: .underPageBackgroundColor))
    #if DEBUG
      .overlay(alignment: .topTrailing) {
        InputDebugOverlay(sample: lastSample, strokeCount: page.strokes.count)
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
  /// Called when an eraser gesture starts.
  var onEraseStart: () -> Void = {}
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }
  /// Called when the eraser gesture ends.
  var onEraseEnd: () -> Void = {}

  var body: some View {
    Rectangle()
      // Paper stays white in dark mode, as on printed pages; night mode is task 6.4.
      .fill(.white)
      .frame(width: size.width, height: size.height)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .overlay {
        StrokeInput(
          strokes: strokes, tool: tool, onSample: onSample, onStroke: onStroke,
          onErase: onErase, onEraseStart: onEraseStart, onEraseEnd: onEraseEnd)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Page")
  }
}

#Preview {
  DocumentView()
}
