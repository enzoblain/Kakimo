import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24

  /// The pages and their undo history, owned by the `NSDocument` behind the window.
  let document: KakimoKit.Document
  /// The page the page commands act on: the last one drawn on or added.
  @State private var currentIndex = 0
  /// The window's undo manager, which the Edit menu's Undo and Redo drive.
  @Environment(\.undoManager) private var undoManager
  /// The selected tool.
  @State private var tool: DrawingTool = .pen
  /// Whether the thumbnails sidebar is shown.
  @State private var showsThumbnails = false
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
  /// How the pages are arranged on the canvas.
  @State private var layout: PageLayout = .single
  /// The scroll offset and visible size, tracked for anchored zooming.
  @State private var viewport = Viewport()
  /// Whether pages are shown inverted.
  @AppStorage(DisplayDefaults.nightMode) private var nightMode = false
  /// The calibrated screen points per physical inch, 0 when not calibrated.
  @AppStorage(DisplayDefaults.screenPointsPerInch) private var screenPointsPerInch: Double = 0

  /// The page the page commands act on, kept in range after deletions and undo.
  private var current: Int { min(currentIndex, document.pages.count - 1) }

  /// The size zoom-to-fit and anchored zoom measure: the row holding the current page.
  private var pageSize: PageSize {
    let row =
      layout.rows(pageCount: document.pages.count).first { $0.contains(current) } ?? [current]
    return PageLayout.rowSize(of: row.map { document.pages[$0].size }, spacing: margin)
  }

  /// The size Zoom to Fit measures: the current row, except in the horizontal strip, where
  /// fitting every page would shrink them all and the current page is what the user wants to see.
  private var fitSize: PageSize {
    layout.scrollsHorizontally ? document.pages[current].size : pageSize
  }

  /// The zoom that shows pages at their printed size, `nil` until calibrated.
  private var realSizeZoom: Double? {
    RealScale.zoom(screenPointsPerInch: screenPointsPerInch)
  }

  private struct Viewport: Equatable {
    var offset: CGPoint = .zero
    var size: CGSize = .zero
  }

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      VStack(spacing: margin) {
        ForEach(layout.rows(pageCount: document.pages.count), id: \.self) { row in
          // Pages of different sizes line up on their top edge, as in a book spread.
          HStack(alignment: .top, spacing: margin) {
            ForEach(row, id: \.self) { index in pageView(at: index) }
          }
        }
      }
      .padding(margin)
      // At least the viewport, so a page smaller than the window stays centered.
      .frame(
        minWidth: viewport.size.width, minHeight: viewport.size.height
      )
      .scrollTargetLayout()
    }
    .safeAreaInset(edge: .leading, spacing: 0) {
      if showsThumbnails {
        HStack(spacing: 0) {
          ThumbnailsSidebar(
            document: document, current: current,
            onSelect: { index in
              currentIndex = index
              withAnimation { scrollPosition.scrollTo(id: document.pages[index].id) }
            },
            onMove: { currentIndex = $0 })
          Divider()
        }
        .background(.regularMaterial)
      }
    }
    .overlay(alignment: .top) {
      if let real = realSizeZoom, zoom == real {
        RealSizeRuler(pointsPerCentimetre: RealScale.length(millimetres: 10, atZoom: real))
      }
    }
    .toolbar {
      ToolbarItem {
        Toggle("Thumbnails", systemImage: "sidebar.leading", isOn: $showsThumbnails)
          .help("Show or hide the page thumbnails")
      }
      ToolbarItem {
        Picker("Tool", selection: $tool) {
          Label("Pen", systemImage: "pencil.tip").tag(DrawingTool.pen)
          Label("Eraser", systemImage: "eraser").tag(DrawingTool.partialEraser)
          Label("Stroke Eraser", systemImage: "eraser.line.dashed").tag(DrawingTool.strokeEraser)
        }
        .pickerStyle(.segmented)
        .help("Choose the pen or an eraser")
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
        actualSize: { setZoom(realSizeZoom ?? 1) },
        fit: { setZoom(Zoom.fit(page: fitSize, in: viewport.size, margin: margin)) }
      )
    )
    .focusedSceneValue(\.pageActions, pageActions)
    .focusedSceneValue(\.layoutActions, LayoutActions(layout: layout, setLayout: { layout = $0 }))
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

  private func pageView(at index: Int) -> some View {
    let page = document.pages[index]
    return PageView(
      size: page.size, background: page.background, zoom: zoom, inverted: nightMode,
      // A hidden active layer shows nothing, so the eraser has nothing to touch in it.
      strokes: page.activeLayer.isVisible ? page.strokes : [],
      strokesBelow: page.visibleStrokesBelow, strokesAbove: page.visibleStrokesAbove,
      tool: tool,
      onSample: { sample in
        if index != currentIndex { currentIndex = index }
        recordSample(sample)
      },
      onStroke: { page.add($0) }, onEraseStart: { page.beginErasure() },
      onErase: { page.erase(leaving: $0) }, onEraseEnd: { page.endErasure() }
    )
    .overlay(alignment: .bottom) {
      Text("\(index + 1)")
        .font(.caption).foregroundStyle(.secondary)
        .offset(y: 18)
        .accessibilityHidden(true)
    }
    .id(page.id)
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
  /// Whether the page is shown inverted (night mode); exports never are.
  var inverted = false
  /// The finished strokes to draw.
  var strokes: [Stroke] = []
  /// The strokes of the visible layers below the active one.
  var strokesBelow: [Stroke] = []
  /// The strokes of the visible layers above the active one.
  var strokesAbove: [Stroke] = []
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
      // Paper keeps its color in dark mode, as on printed pages; night mode inverts it below.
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
          tool: tool, onSample: onSample, onStroke: onStroke, onErase: onErase,
          onEraseStart: onEraseStart, onEraseEnd: onEraseEnd)
      }
      // Inverting the view only changes what is shown: the renderers and exports are untouched.
      .modifier(NightMode(isOn: inverted))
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

/// Inverts what a view shows when on; the page's data and its exports stay as they are.
private struct NightMode: ViewModifier {
  let isOn: Bool

  func body(content: Content) -> some View {
    if isOn { content.colorInvert() } else { content }
  }
}

/// The page layout of the focused document window, driven by the View menu.
struct LayoutActions {
  var layout: PageLayout
  var setLayout: (PageLayout) -> Void
}

private struct LayoutActionsKey: FocusedValueKey {
  typealias Value = LayoutActions
}

extension FocusedValues {
  /// The focused window's layout commands, `nil` when no document is focused.
  var layoutActions: LayoutActions? {
    get { self[LayoutActionsKey.self] }
    set { self[LayoutActionsKey.self] = newValue }
  }
}
