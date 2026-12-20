import AppKit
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
  /// The text selected on a page, `nil` when none is.
  @State private var textSelection: PageTextSelection?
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
  /// Reads the PDF's outline, links and text; `nil` for a document without a PDF.
  @State private var navigator: PDFNavigator?
  /// Whether the outline and search sidebar is shown.
  @State private var showsSidebar = false
  /// What the sidebar lists.
  @State private var sidebarMode: SidebarMode = .outline
  /// The text the sidebar searches for.
  @State private var query = ""
  /// The matches of `query`, highlighted on their pages.
  @State private var hits: [PDFSearchHit] = []
  /// The match last shown, an index into `hits`.
  @State private var selectedHit: Int?
  /// The pages jumps came from, for Back.
  @State private var history = PageHistory()
  @FocusState private var searchFocused: Bool

  /// The page the page commands act on, kept in range after deletions and undo.
  private var current: Int { min(currentIndex, document.pages.count - 1) }

  /// The size zoom-to-fit measures: the current page's.
  private var pageSize: PageSize { document.pages[current].size }

  /// A text selection and the page it is on.
  private struct PageTextSelection {
    var page: Page
    var selection: PDFTextSelection
  }

  private struct Viewport: Equatable {
    var offset: CGPoint = .zero
    var size: CGSize = .zero
  }

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      // Lazy: only the pages near the viewport are built, which keeps a 200-page PDF smooth.
      LazyVStack(spacing: margin) {
        ForEach(Array(document.pages.enumerated()), id: \.element.id) { index, page in
          pageView(at: index, page: page)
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
          Label("Select Text", systemImage: "text.cursor").tag(DrawingTool.selectText)
          Label("Hand", systemImage: "hand.point.up").tag(DrawingTool.hand)
        }
        .pickerStyle(.segmented)
        .help("Choose the pen, an eraser, text selection or the hand, which follows links")
      }
      if navigator != nil {
        ToolbarItem {
          Toggle("Outline and Search", systemImage: "sidebar.leading", isOn: $showsSidebar)
            .help("Show or hide the outline and search")
        }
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
    .safeAreaInset(edge: .leading, spacing: 0) { sidebar }
    .onAppear { navigator = PDFNavigator(document: document) }
    .onChange(of: query) {
      hits = navigator?.search(query) ?? []
      selectedHit = nil
    }
    .focusedSceneValue(\.navigationActions, navigationActions)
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
    .focusedSceneValue(\.textActions, textActions)
    .focusedSceneValue(\.exportActions, exportActions)
    .onChange(of: tool) { textSelection = nil }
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

  /// The File menu's export and print commands.
  private var exportActions: ExportActions {
    ExportActions(
      exportPDF: { DocumentExport.savePDF(of: document) },
      exportPNG: { DocumentExport.saveImages(of: document, format: .png) },
      exportSVG: { DocumentExport.saveImages(of: document, format: .svg) },
      printDocument: { DocumentExport.printDocument(document) })
  }

  /// The Edit menu's commands on the selected text.
  private var textActions: TextActions {
    TextActions(
      hasSelection: textSelection != nil,
      copy: {
        guard let selected = textSelection?.selection else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(selected.text, forType: .string)
      },
      highlight: {
        guard let chosen = textSelection else { return }
        chosen.page.add(Highlight(rects: chosen.selection.rects))
        textSelection = nil
      })
  }

  /// The outline and search sidebar, when shown.
  @ViewBuilder private var sidebar: some View {
    if showsSidebar, let navigator {
      HStack(spacing: 0) {
        PDFSidebar(
          navigator: navigator, mode: $sidebarMode, query: $query,
          searchFocused: $searchFocused, hits: hits, selectedHit: selectedHit,
          onOpenPage: { go(to: $0) }, onOpenHit: openHit)
        Divider()
      }
    }
  }

  /// The Go menu's commands.
  private var navigationActions: NavigationActions {
    NavigationActions(
      back: goBack, canGoBack: history.canGoBack,
      find: {
        showsSidebar = true
        sidebarMode = .search
        searchFocused = true
      },
      hasPDF: navigator != nil)
  }

  /// One page of the canvas, with its number below.
  private func pageView(at index: Int, page: Page) -> some View {
    PageView(
      size: page.size, background: page.background, pdfPage: document.pdfPage(of: page),
      links: navigator?.links(onPage: index) ?? [],
      matches: hits.filter { $0.page == index }.flatMap(\.rects),
      onLink: follow,
      zoom: zoom,
      // A hidden active layer shows nothing, so the eraser has nothing to touch in it.
      strokes: page.activeLayer.isVisible ? page.strokes : [],
      strokesBelow: page.visibleStrokesBelow, strokesAbove: page.visibleStrokesAbove,
      highlights: page.highlights,
      selection: textSelection?.page === page ? textSelection?.selection.rects ?? [] : [],
      tool: tool,
      onSelectText: { drag in
        guard let drag else {
          textSelection = nil
          return
        }
        if index != currentIndex { currentIndex = index }
        textSelection = document.selectText(on: page, from: drag.0, to: drag.1)
          .map { PageTextSelection(page: page, selection: $0) }
      },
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
  }

  /// Scrolls a page to the top of the window and makes it the current page.
  private func show(_ index: Int) {
    guard document.pages.indices.contains(index) else { return }
    currentIndex = index
    scrollPosition.scrollTo(id: document.pages[index].id, anchor: .top)
  }

  /// Jumps to a page, remembering the one left so Back returns to it.
  private func go(to index: Int) {
    history.record(leaving: current, for: index)
    show(index)
  }

  /// Returns to the page the last jump came from.
  private func goBack() {
    if let index = history.goBack() { show(index) }
  }

  /// Follows a clicked link: to a page of the document, or to a URL in the default app.
  private func follow(_ target: PDFLinkTarget) {
    switch target {
    case .page(let index): go(to: index)
    case .url(let url): NSWorkspace.shared.open(url)
    }
  }

  /// Shows a search result; its highlight is already drawn on its page.
  private func openHit(_ index: Int) {
    guard hits.indices.contains(index) else { return }
    selectedHit = index
    go(to: hits[index].page)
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
  /// The PDF page drawn as the paper, replacing the pattern of `background`.
  var pdfPage: CGPDFPage?
  /// The PDF page's links.
  var links: [PDFLink] = []
  /// The areas of the search results on this page, in page coordinates.
  var matches: [CGRect] = []
  /// Called with the target of a link that was clicked.
  var onLink: (PDFLinkTarget) -> Void = { _ in }
  /// The zoom factor, 1 being 100 %.
  var zoom: Double = 1
  /// The finished strokes to draw.
  var strokes: [Stroke] = []
  /// The strokes of the visible layers below the active one.
  var strokesBelow: [Stroke] = []
  /// The strokes of the visible layers above the active one.
  var strokesAbove: [Stroke] = []
  /// The highlights over the page's text.
  var highlights: [Highlight] = []
  /// The areas of the selected text.
  var selection: [CGRect] = []
  /// The selected tool.
  var tool: DrawingTool = .pen
  /// Called as a text selection drag moves, `nil` when a click cleared the selection.
  var onSelectText: ((CGPoint, CGPoint)?) -> Void = { _ in }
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
          pdfPage: pdfPage,
          strokes: strokes,
          strokesBelow: strokesBelow, strokesAbove: strokesAbove,
          highlights: highlights, selection: selection,
          tool: tool, onSelectText: onSelectText, links: links, matches: matches, onLink: onLink,
          onSample: onSample, onStroke: onStroke,
          onErase: onErase,
          onEraseStart: onEraseStart, onEraseEnd: onEraseEnd)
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

/// The text commands of the focused document window, called by the Edit menu.
struct TextActions {
  var hasSelection: Bool
  var copy: () -> Void
  var highlight: () -> Void
}

private struct TextActionsKey: FocusedValueKey {
  typealias Value = TextActions
}

extension FocusedValues {
  /// The focused window's text commands, `nil` when no document is focused.
  var textActions: TextActions? {
    get { self[TextActionsKey.self] }
    set { self[TextActionsKey.self] = newValue }
  }
}

/// The navigation commands of the focused document window, called by the Go menu.
struct NavigationActions {
  var back: () -> Void
  var canGoBack: Bool
  var find: () -> Void
  var hasPDF: Bool
}

private struct NavigationActionsKey: FocusedValueKey {
  typealias Value = NavigationActions
}

extension FocusedValues {
  /// The focused window's navigation commands, `nil` when no document is focused.
  var navigationActions: NavigationActions? {
    get { self[NavigationActionsKey.self] }
    set { self[NavigationActionsKey.self] = newValue }
  }
}
