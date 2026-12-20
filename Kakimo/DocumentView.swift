import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24
  /// How far a pasted copy sits from the original, so it does not hide it.
  private static let pasteOffset = 12.0

  /// The pages and their undo history, owned by the `NSDocument` behind the window.
  let document: KakimoKit.Document
  /// The page the page commands act on: the last one drawn on or added.
  @State private var currentIndex = 0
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
  /// Whether the layers panel is shown.
  @State private var showsLayers = false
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

  /// The page the page commands act on, kept in range after deletions and undo.
  private var current: Int { min(currentIndex, document.pages.count - 1) }

  /// The size zoom-to-fit measures: the current page's.
  private var pageSize: PageSize { document.pages[current].size }

  private struct Viewport: Equatable {
    var offset: CGPoint = .zero
    var size: CGSize = .zero
  }

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      VStack(spacing: margin) {
        ForEach(Array(document.pages.enumerated()), id: \.element.id) { index, page in
          pageView(page, at: index)
            .overlay(alignment: .bottom) {
              Text("\(index + 1)")
                .font(.caption).foregroundStyle(.secondary)
                .offset(y: 18)
                .accessibilityHidden(true)
            }
        }
      }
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
        Menu("Selection", systemImage: "selection.pin.in.out") {
          Picker("Selection", selection: $tool) {
            Label("Select Object", systemImage: "cursorarrow.click").tag(DrawingTool.selectObject)
            Label("Select Rectangle", systemImage: "rectangle.dashed")
              .tag(DrawingTool.selectRectangle)
            Label("Select Lasso", systemImage: "lasso").tag(DrawingTool.selectLasso)
          }
          .pickerStyle(.inline)
        }
        .help(
          "Select strokes on any layer by tapping, dragging a rectangle or a lasso; drag the handles to resize or rotate them"
        )
      }
      ToolbarItem {
        Toggle(
          "Vertical Space", systemImage: "arrow.up.and.down.text.horizontal",
          isOn: Binding(
            get: { tool == .verticalSpace },
            set: { tool = $0 ? .verticalSpace : .pen })
        )
        .help("Drag down from a height of the page to push everything below it down")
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
      ToolbarItem {
        Toggle("Layers", systemImage: "square.3.layers.3d", isOn: $showsLayers)
          .help("Show or hide the layers panel")
      }
    }
    .inspector(isPresented: $showsLayers) {
      LayersPanel(page: document.pages[current])
        .inspectorColumnWidth(min: 180, ideal: 220, max: 320)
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
    .focusedSceneValue(\.pageActions, pageActions)
    .focusedSceneValue(\.selectionActions, selectionActions)
    .onAppear { document.undoManager = undoManager }
    .onChange(of: undoManager) { document.undoManager = undoManager }
    .background(Color(nsColor: .underPageBackgroundColor))
    #if DEBUG
      .overlay(alignment: .topTrailing) {
        InputDebugOverlay(sample: lastSample, strokeCount: document.pages[current].strokes.count)
        .padding(margin)
      }
    #endif
  }

  /// One page of the canvas, wired to the document.
  private func pageView(_ page: Page, at index: Int) -> PageView {
    return PageView(
      size: page.size, background: page.background, zoom: zoom,
      // A hidden active layer shows nothing, so the eraser has nothing to touch in it.
      strokes: page.activeLayer.isVisible ? page.strokes : [],
      strokesBelow: page.visibleStrokesBelow, strokesAbove: page.visibleStrokesAbove,
      layers: page.layers, selection: page.selection,
      tool: tool, pen: activePen, snapsToGrid: snapsToGrid, snapsAngles: snapsAngles,
      // Any press makes this the current page, whatever the tool, so the page and layer
      // commands act on the page last worked on.
      onPress: { if index != currentIndex { currentIndex = index } },
      onSample: recordSample,
      onStroke: { page.add($0) }, onEraseStart: { page.beginErasure() },
      onErase: { page.erase(leaving: $0) }, onEraseEnd: { page.endErasure() },
      onSelect: { page.select($0, extending: $1) },
      onInsertSpace: { document.insertSpace(at: $0, amount: $1, onPage: index) },
      onTransform: { page.apply($0) },
      onCopy: { copySelection(of: page) }, onPaste: { paste(into: page) }
    )
  }

  /// Puts the page's selected strokes on the system clipboard.
  private func copySelection(of page: Page) {
    if let copied = page.copySelection() { StrokePasteboard.write(copied) }
  }

  /// Pastes the strokes on the system clipboard onto the page, a little off the original.
  private func paste(into page: Page) {
    guard let clipboard = StrokePasteboard.read() else { return }
    page.paste(clipboard, dx: Self.pasteOffset, dy: Self.pasteOffset)
  }

  /// The Edit and Arrange menus' commands, acting on the current page's selection.
  private var selectionActions: SelectionActions {
    let page = document.pages[current]
    return SelectionActions(
      hasSelection: !page.selection.isEmpty,
      duplicate: { page.duplicateSelection(offset: Self.pasteOffset) },
      reorder: { page.reorderSelection($0) },
      recolor: { page.recolorSelection($0) },
      setWidth: { page.setSelectionWidth($0) })
  }

  /// The Page menu's commands, acting on the current page.
  private var pageActions: PageActions {
    PageActions(
      add: {
        // Without a chosen default, a new page keeps the paper format of the last one.
        if pageTemplates.defaultID == nil {
          document.addPage()
        } else {
          document.addPage(template: pageTemplates.defaultTemplate)
        }
        currentIndex = document.pages.count - 1
      },
      duplicate: {
        if document.duplicatePage(at: current) != nil { currentIndex = current + 1 }
      },
      delete: { document.deletePage(at: current) },
      moveUp: {
        if document.movePage(from: current, to: current - 1) { currentIndex = current - 1 }
      },
      moveDown: {
        if document.movePage(from: current, to: current + 1) { currentIndex = current + 1 }
      },
      paper: document.pages[current].background,
      setPaper: { document.pages[current].setBackground($0) },
      pageSize: document.pages[current].size,
      setPageSize: { document.pages[current].setSize($0) },
      makeTemplate: { document.pages[current].template(named: $0) },
      applyTemplate: { document.pages[current].apply($0) },
      canDelete: document.pages.count > 1,
      canMoveUp: current > 0,
      canMoveDown: current < document.pages.count - 1
    )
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
  /// The paper.
  var background: PageBackground = .plain
  /// The zoom factor, 1 being 100 %.
  var zoom: Double = 1
  /// The finished strokes to draw.
  var strokes: [Stroke] = []
  /// The strokes of the visible layers below the active one.
  var strokesBelow: [Stroke] = []
  /// The strokes of the visible layers above the active one.
  var strokesAbove: [Stroke] = []
  /// Every layer of the page, for selection.
  var layers: [Layer] = []
  /// The selected strokes.
  var selection: Set<StrokeReference> = []
  /// The selected tool.
  var tool: DrawingTool = .pen
  /// The style of the strokes drawn by the selected tool.
  var pen: Pen = .standard
  /// Whether shape endpoints snap to the grid.
  var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps.
  var snapsAngles = false
  /// Called when the pointer or the pen presses on the page, whatever the tool.
  var onPress: () -> Void = {}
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
  /// Called with the strokes a selection gesture picked and whether to extend the selection.
  var onSelect: (Set<StrokeReference>, Bool) -> Void = { _, _ in }
  /// Called with the height where a space gesture started and the distance dragged down.
  var onInsertSpace: (Double, Double) -> Void = { _, _ in }
  /// Called with the edit a handle or body drag of the selection produced.
  var onTransform: (SelectionEdit) -> Void = { _ in }
  /// Called when the Edit menu copies the selection.
  var onCopy: () -> Void = {}
  /// Called when the Edit menu pastes the clipboard.
  var onPaste: () -> Void = {}

  var body: some View {
    Rectangle()
      // Paper keeps its color in dark mode, as on printed pages; night mode is task 6.4.
      // The input view draws the pattern; this fill gives the page its shadow.
      .fill(
        Color(
          .sRGB, red: background.paperColor[0], green: background.paperColor[1],
          blue: background.paperColor[2], opacity: background.paperColor[3])
      )
      .frame(width: size.width * zoom, height: size.height * zoom)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .overlay {
        StrokeInput(
          pageSize: CGSize(width: size.width, height: size.height), background: background,
          strokes: strokes,
          strokesBelow: strokesBelow, strokesAbove: strokesAbove,
          layers: layers, selection: selection,
          tool: tool, pen: pen, snapsToGrid: snapsToGrid, snapsAngles: snapsAngles,
          onPress: onPress, onSample: onSample, onStroke: onStroke, onErase: onErase,
          onEraseStart: onEraseStart, onEraseEnd: onEraseEnd, onSelect: onSelect,
          onInsertSpace: onInsertSpace, onTransform: onTransform, onCopy: onCopy,
          onPaste: onPaste)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Page")
  }
}

#Preview {
  DocumentView(document: KakimoKit.Document())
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

/// The page commands of the focused document window, called by the Page menu.
struct PageActions {
  var add: () -> Void
  var duplicate: () -> Void
  var delete: () -> Void
  var moveUp: () -> Void
  var moveDown: () -> Void
  var paper: PageBackground
  var setPaper: (PageBackground) -> Void
  var pageSize: PageSize
  var setPageSize: (PageSize) -> Void
  var makeTemplate: (String) -> PageTemplate
  var applyTemplate: (PageTemplate) -> Void
  var canDelete: Bool
  var canMoveUp: Bool
  var canMoveDown: Bool
}

private struct PageActionsKey: FocusedValueKey {
  typealias Value = PageActions
}

extension FocusedValues {
  /// The focused window's page commands, `nil` when no document is focused.
  var pageActions: PageActions? {
    get { self[PageActionsKey.self] }
    set { self[PageActionsKey.self] = newValue }
  }
}
