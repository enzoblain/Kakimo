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
  /// The style of each drawing tool, kept apart so switching tools keeps their settings.
  @State private var pens: [DrawingTool: Pen] = [
    .pen: .standard, .highlighter: .highlighter, .whiteout: .whiteout,
  ]
  /// Whether shape endpoints snap to the grid.
  @State private var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps.
  @State private var snapsAngles = false
  /// Whether the style popover is open.
  @State private var showsStyle = false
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

  private let pageSize = PageSize.a4

  private struct Viewport: Equatable {
    var offset: CGPoint = .zero
    var size: CGSize = .zero
  }

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      PageView(
        size: pageSize, zoom: zoom, strokes: page.strokes, tool: tool, pen: activePen,
        snapsToGrid: snapsToGrid, snapsAngles: snapsAngles, onSample: recordSample,
        onStroke: { page.add($0) }, onEraseStart: { page.beginErasure() },
        onErase: { page.erase(leaving: $0) }, onEraseEnd: { page.endErasure() }
      )
      .padding(margin)
      // At least the viewport, so a page smaller than the window stays centered.
      .frame(
        minWidth: viewport.size.width, minHeight: viewport.size.height)
    }
    .toolbar {
      ToolbarItem {
        Picker("Tool", selection: $tool) {
          Label("Pen", systemImage: "pencil.tip").tag(DrawingTool.pen)
          Label("Eraser", systemImage: "eraser").tag(DrawingTool.partialEraser)
          Label("Stroke Eraser", systemImage: "eraser.line.dashed").tag(DrawingTool.strokeEraser)
          Label("Highlighter", systemImage: "highlighter").tag(DrawingTool.highlighter)
          Label("Whiteout", systemImage: "square.fill").tag(DrawingTool.whiteout)
          Label("Laser Pointer", systemImage: "dot.radiowaves.left.and.right")
            .tag(DrawingTool.laser)
        }
        .pickerStyle(.segmented)
        .help("Choose a drawing tool, an eraser or the laser pointer")
      }
      ToolbarItem {
        Menu("Shapes", systemImage: "square.on.circle") {
          Picker("Shape", selection: $tool) {
            Label("Line", systemImage: "line.diagonal").tag(DrawingTool.shape(.line))
            Label("Rectangle", systemImage: "rectangle").tag(DrawingTool.shape(.rectangle))
            Label("Ellipse", systemImage: "circle").tag(DrawingTool.shape(.ellipse))
            Label("Arrow", systemImage: "arrow.right").tag(DrawingTool.shape(.arrow))
            Label("Double Arrow", systemImage: "arrow.left.arrow.right")
              .tag(DrawingTool.shape(.doubleArrow))
            Label("Axes", systemImage: "chart.xyaxis.line").tag(DrawingTool.shape(.axes))
            Label("Spline", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
              .tag(DrawingTool.spline)
            Label("Shape Recognition", systemImage: "wand.and.sparkles")
              .tag(DrawingTool.recognizer)
          }
          .pickerStyle(.inline)
        }
        .help(
          "Draw a line, rectangle, ellipse, arrow, axes or spline; a spline ends on a double click")
      }
      ToolbarItem {
        Menu("Geometry", systemImage: "triangle") {
          Picker("Instrument", selection: $tool) {
            Label("Set Square", systemImage: "triangle").tag(DrawingTool.setSquare)
            Label("Compass", systemImage: "circle.dotted").tag(DrawingTool.compass)
          }
          .pickerStyle(.inline)
          Divider()
          Toggle("Snap to Grid", isOn: $snapsToGrid)
          Toggle("Snap to 15° Angles", isOn: $snapsAngles)
        }
        .help(
          "Set square and compass to draw straight lines and arcs; snap to a grid or 15° steps")
      }
      ToolbarItem {
        Button("Style", systemImage: "paintpalette") { showsStyle.toggle() }
          .disabled(!tool.drawsStrokes)
          .help("Color, opacity, width, dashes and fill")
          .popover(isPresented: $showsStyle) {
            StyleControls(
              pen: Binding(get: { activePen }, set: { pens[tool.styleTool] = $0 }), tool: tool)
          }
      }
      ToolbarItem {
        Button("Default Tool", systemImage: "arrow.uturn.backward.circle") {
          tool = .pen
          pens[.pen] = .standard
        }
        .help("Back to the default pen: thin black ink")
      }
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
        fit: { setZoom(Zoom.fit(page: pageSize, in: viewport.size, margin: margin)) }
      )
    )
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

  /// Sets the zoom and scrolls so the point under `anchor` (the viewport center by default)
  /// stays where it was.
  private func setZoom(_ requested: Double, anchor: CGPoint? = nil) {
    let new = Zoom.clamped(requested)
    guard new != zoom else { return }
    let fixed = anchor ?? CGPoint(x: viewport.size.width / 2, y: viewport.size.height / 2)
    let offset = Zoom.offset(
      keeping: fixed, from: viewport.offset, page: pageSize, in: viewport.size,
      margin: margin, oldZoom: zoom, newZoom: new)
    zoom = new
    scrollPosition.scrollTo(point: offset)
  }

  /// The style of the selected tool's strokes.
  private var activePen: Pen { pens[tool.styleTool] ?? .standard }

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
  /// The selected tool.
  var tool: DrawingTool = .pen
  /// The style of the strokes drawn by the selected tool.
  var pen: Pen = .standard
  /// Whether shape endpoints snap to the grid.
  var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps.
  var snapsAngles = false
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
      .frame(width: size.width * zoom, height: size.height * zoom)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .overlay {
        StrokeInput(
          pageSize: CGSize(width: size.width, height: size.height), strokes: strokes,
          tool: tool, pen: pen, snapsToGrid: snapsToGrid, snapsAngles: snapsAngles,
          onSample: onSample, onStroke: onStroke, onErase: onErase,
          onEraseStart: onEraseStart, onEraseEnd: onEraseEnd)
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
