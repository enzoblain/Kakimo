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
  /// The zoom factor, 1 being 100 %.
  @State private var zoom: Double = 1
  /// The zoom when the current pinch began, `nil` outside a pinch.
  @State private var pinchStartZoom: Double?
  /// The scroll position, driven by code so zooming can keep its anchor still.
  @State private var scrollPosition = ScrollPosition(edge: .top)
  /// The scroll offset and visible size, tracked for anchored zooming.
  @State private var viewport = Viewport()

  private let page = PageSize.a4

  private struct Viewport: Equatable {
    var offset: CGPoint = .zero
    var size: CGSize = .zero
  }

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      PageView(size: page, zoom: zoom, strokes: strokes, onSample: recordSample) {
        strokes.append($0)
      }
      .padding(margin)
      // At least the viewport, so a page smaller than the window stays centered.
      .frame(
        minWidth: viewport.size.width, minHeight: viewport.size.height)
    }
    .scrollPosition($scrollPosition)
    .onScrollGeometryChange(for: Viewport.self) {
      Viewport(offset: $0.contentOffset, size: $0.containerSize)
    } action: { _, new in
      viewport = new
    }
    .gesture(
      MagnifyGesture()
        .onChanged { value in
          let start = pinchStartZoom ?? zoom
          pinchStartZoom = start
          let anchor = CGPoint(
            x: value.startLocation.x, y: value.startLocation.y)
          setZoom(start * value.magnification, anchor: anchor)
        }
        .onEnded { _ in pinchStartZoom = nil }
    )
    .focusedSceneValue(
      \.zoomActions,
      ZoomActions(
        zoomIn: { setZoom(Zoom.stepped(from: zoom, zoomingIn: true)) },
        zoomOut: { setZoom(Zoom.stepped(from: zoom, zoomingIn: false)) },
        actualSize: { setZoom(1) },
        fit: { setZoom(Zoom.fit(page: page, in: viewport.size, margin: margin)) }
      )
    )
    .background(Color(nsColor: .underPageBackgroundColor))
    #if DEBUG
      .overlay(alignment: .topTrailing) {
        InputDebugOverlay(sample: lastSample, strokeCount: strokes.count)
        .padding(margin)
      }
    #endif
  }

  /// Sets the zoom and scrolls so the point under `anchor` (the viewport center by default)
  /// stays where it was.
  private func setZoom(_ requested: Double, anchor: CGPoint? = nil) {
    let new = Zoom.clamped(requested)
    guard new != zoom else { return }
    let fixed = anchor ?? CGPoint(x: viewport.size.width / 2, y: viewport.size.height / 2)
    let offset = Zoom.offset(
      keeping: fixed, from: viewport.offset, page: page, in: viewport.size,
      margin: margin, oldZoom: zoom, newZoom: new)
    zoom = new
    scrollPosition.scrollTo(point: offset)
  }

  private func recordSample(_ sample: InputSample) {
    // Only the debug overlay reads samples: release builds skip the per-event view update.
    #if DEBUG
      lastSample = sample
    #endif
  }
}

/// One page, drawn at the given zoom, that takes pen, mouse and trackpad input.
struct PageView: View {
  /// The page size.
  let size: PageSize
  /// The zoom factor, 1 being 100 %.
  var zoom: Double = 1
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
      .frame(width: size.width * zoom, height: size.height * zoom)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .overlay {
        StrokeInput(
          pageSize: CGSize(width: size.width, height: size.height), strokes: strokes,
          onSample: onSample, onStroke: onStroke)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Page")
  }
}

#Preview {
  DocumentView()
}

/// The zoom commands of the focused document window, called by the View menu.
struct ZoomActions {
  var zoomIn: () -> Void
  var zoomOut: () -> Void
  var actualSize: () -> Void
  var fit: () -> Void
}

private struct ZoomActionsKey: FocusedValueKey {
  typealias Value = ZoomActions
}

extension FocusedValues {
  /// The focused window's zoom commands, `nil` when no document is focused.
  var zoomActions: ZoomActions? {
    get { self[ZoomActionsKey.self] }
    set { self[ZoomActionsKey.self] = newValue }
  }
}
