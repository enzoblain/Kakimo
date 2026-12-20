import AppKit
import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24
  /// The room between the window edge and the pages: the margin plus the extra scroll space.
  private var contentMargin: CGFloat { metrics.contentMargin }
  /// The canvas spacing under the current settings.
  private var metrics: CanvasMetrics {
    CanvasMetrics(margin: margin, extraScroll: GeneralSettingsStore.shared.settings.extraScroll)
  }
  /// How far a pasted copy sits from the original, so it does not hide it.
  private static let pasteOffset = 12.0

  /// The pages and their undo history, owned by the `NSDocument` behind the window.
  let document: KakimoKit.Document
  /// The page the page commands act on: the last one drawn on or added.
  @State private var currentIndex = 0
  /// The formula the LaTeX sheet is open for, `nil` when it is closed.
  @State private var formulaRequest: FormulaRequest?
  /// The window's undo manager, which the Edit menu's Undo and Redo drive.
  @Environment(\.undoManager) private var undoManager
  /// The selected tool.
  @State private var tool: DrawingTool = .pen
  /// Whether the thumbnails sidebar is shown.
  @State private var showsThumbnails = false
  /// The style of each drawing tool, kept apart so switching tools keeps their settings.
  @State private var pens = DrawingTool.savedStyles(DrawingSettingsStore.shared.styles)
  /// Whether the shape tools and the recognizer draw as the pen or as the highlighter.
  @State private var shapeInk: DrawingTool = .pen
  /// The font, size, alignment and color of text boxes.
  @State private var textStyle = TextBox(x: 0, y: 0)
  /// Changes when editing starts on a box, so the style popover shows that box's values.
  @State private var styleVersion = 0
  /// Whether shape endpoints snap to the grid; saved, as in Xournal++.
  @AppStorage(SnappingDefaults.snapsToGridKey) private var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps; saved.
  @AppStorage(SnappingDefaults.snapsAnglesKey) private var snapsAngles = false
  /// Whether the set square is laid on the current page, over the selected tool.
  @State private var showsSetSquare = false
  /// Whether the style popover is open.
  @State private var showsStyle = false
  /// The text selected on a page, `nil` when none is.
  @State private var textSelection: PageTextSelection?
  /// Whether dragging with Select Text takes the text inside a rectangle instead of reading
  /// from one point to the other; ⌥ switches it for one drag.
  @State private var textRectangle = false
  /// Whether the layers panel is shown.
  @State private var showsLayers = false
  /// The latest input sample, shown by the debug overlay.
  @State private var lastSample: InputSample?
  /// Whether debug builds show the input overlay: off unless the hidden default
  /// `showsInputOverlay` is set, with `defaults write io.github.enzoblain.Kakimo showsInputOverlay -bool YES`.
  @AppStorage("showsInputOverlay") private var showsInputOverlay = false
  /// The zoom factor, 1 being 100 %.
  @State private var zoom: Double = 1
  /// The zoom when the current pinch began, `nil` outside a pinch.
  @State private var pinchStartZoom: Double?
  /// The scroll position, driven by code so zooming can keep its anchor still.
  @State private var scrollPosition = ScrollPosition(edge: .top)
  /// How the pages are arranged on the canvas.
  @AppStorage("viewLayout") private var savedLayout = PageLayout.single.storageKey
  private var layout: PageLayout {
    get { PageLayout(storageKey: savedLayout) ?? .single }
    nonmutating set { savedLayout = newValue.storageKey }
  }
  /// Empty cells before the first page, so a cover can sit alone.
  @State private var firstPageOffset = 0
  /// Whether rows read from right to left.
  @State private var rightToLeft = false
  /// Whether rows run from the bottom of the canvas up.
  @State private var bottomToTop = false
  /// The zoom the window opens at, from Settings.
  @AppStorage(DisplayDefaults.openingZoom) private var openingZoom = OpeningZoom.actualSize
  /// Whether the opening zoom was applied, once the window had a size.
  @State private var appliedOpeningZoom = false
  /// The scroll offset and visible size, tracked for anchored zooming.
  @State private var viewport = Viewport()
  /// Until when scrolling does not change the current page: a jump just chose it.
  @State private var ignoresScrollUntil = Date.distantPast
  /// Whether pages are shown inverted.
  @AppStorage(DisplayDefaults.nightMode) private var nightMode = false
  /// Whether the thumbnails and outline sidebars sit on the right, from Settings.
  @AppStorage(DisplayDefaults.sidebarsOnRight) private var sidebarsOnRight = false
  /// The calibrated screen points per physical inch, 0 when not calibrated.
  @AppStorage(DisplayDefaults.screenPointsPerInch) private var screenPointsPerInch: Double = 0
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
  @State private var history = PageHistory<Page.ID>()
  /// The toolbar controls shown and the toolbox's place, shared by every window.
  @Bindable private var toolbarLayout = ToolbarLayoutStore.shared
  /// Whether the toolbar customization sheet is open.
  @State private var customizesToolbar = false
  @FocusState private var searchFocused: Bool

  /// Whether the document is presented: one page, full window, laser pointer.
  @State private var presenting = false
  /// The tool to give back when the presentation ends.
  @State private var toolBeforePresenting: DrawingTool = .pen
  /// Whether the presentation put the window in full screen, and so must take it out.
  @State private var enteredFullScreen = false
  /// The page the page commands act on, kept in range after deletions and undo.
  private var current: Int { min(currentIndex, document.pages.count - 1) }

  /// The layout with its reading-order options, which says what each row holds.
  private var arrangement: PageArrangement {
    PageArrangement(
      layout: layout, firstPageOffset: firstPageOffset, rightToLeft: rightToLeft,
      bottomToTop: bottomToTop)
  }

  /// The layout commands of this window, for the menu and the toolbar.
  private var layoutActions: LayoutActions {
    LayoutActions(
      arrangement: arrangement,
      set: {
        layout = $0.layout
        firstPageOffset = $0.firstPageOffset
        rightToLeft = $0.rightToLeft
        bottomToTop = $0.bottomToTop
        // The rows changed: keep the page being read in view.
        Task { @MainActor in show(current) }
      })
  }

  /// The size zoom-to-fit and anchored zoom measure: the row holding the current page.
  private var pageSize: PageSize {
    let row =
      arrangement.rows(pageCount: document.pages.count).first { $0.contains(current) } ?? [current]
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

  /// Every page, in the chosen layout.
  @ViewBuilder private var pageStack: some View {
    // Lazy: only the pages near the viewport are built, which keeps a 200-page PDF smooth.
    if layout.scrollsHorizontally {
      LazyHStack(alignment: .top, spacing: margin) {
        // The arrangement's one row, so Right to Left shows the strip mirrored.
        ForEach(arrangement.rows(pageCount: document.pages.count).first ?? [], id: \.self) {
          index in
          let page = document.pages[index]
          pageView(at: index, page: page).id(page.id)
        }
      }
    } else {
      LazyVStack(spacing: margin) {
        ForEach(arrangement.rows(pageCount: document.pages.count), id: \.self) { row in
          // Pages of different sizes line up on their top edge, as in a book spread.
          HStack(alignment: .top, spacing: margin) {
            ForEach(row, id: \.self) { index in
              let page = document.pages[index]
              // The page's own identity, so its input view never passes to another page
              // after a move, and a jump can aim at a page inside a wide row.
              pageView(at: index, page: page).id(page.id)
            }
          }
        }
      }
    }
  }

  /// A text selection and the page it is on.
  private struct PageTextSelection {
    var page: Page
    var selection: PDFTextSelection
    /// What was picked, to pick again when the selection type changes.
    var pick: TextPick
  }

  /// The visible document area: the scroll view less the sidebars and the toolbar over it.
  private struct Viewport: Equatable {
    /// How far the content is scrolled from its top leading corner, as `scrollTo(point:)`
    /// takes it.
    var offset: CGPoint = .zero
    /// The size of the visible area.
    var size: CGSize = .zero

    init() {}

    init(_ geometry: ScrollGeometry) {
      // At rest the scroll view reports an offset of minus its insets (the open sidebars and the
      // toolbar), while `scrollTo(point:)` counts from the content's edge.
      offset = CGPoint(
        x: geometry.contentOffset.x + geometry.contentInsets.leading,
        y: geometry.contentOffset.y + geometry.contentInsets.top)
      // The container already leaves the insets out: it is the area the pages are seen in.
      size = geometry.containerSize
    }
  }

  var body: some View {
    Group {
      if presenting {
        presentation
      } else {
        editor
      }
    }
    .focusedSceneValue(
      \.presentationActions,
      PresentationActions(isPresenting: presenting, toggle: togglePresentation))
  }

  /// The page on its own, fitted to the window on a black ground, for a talk or a lecture.
  private var presentation: some View {
    GeometryReader { geometry in
      let page = document.pages[current]
      let fit = Zoom.fit(page: page.size, in: geometry.size, margin: 0)
      pageView(at: current, page: page, zoom: fit, numbered: false)
        .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .background(.black)
    .ignoresSafeArea()
    .background(PresentationKeys(onCommand: perform))
    .accessibilityLabel("Presentation, page \(current + 1) of \(document.pages.count)")
    // Any tool stays usable while presenting, as in Xournal++: the Tools menu and its shortcuts.
    .focusedSceneValue(
      \.toolActions,
      toolActions
    )
  }

  /// Moves through the presented pages, or ends the presentation.
  private func perform(_ command: PresentationCommand) {
    let last = document.pages.count - 1
    switch command {
    case .next: currentIndex = min(current + 1, last)
    case .previous: currentIndex = max(current - 1, 0)
    case .first: currentIndex = 0
    case .last: currentIndex = last
    case .exit: togglePresentation()
    }
  }

  /// Starts or ends the presentation, entering and leaving full screen with it.
  private func togglePresentation() {
    let window = NSApp.keyWindow
    if presenting {
      presenting = false
      tool = toolBeforePresenting
      // The user may have left full screen meanwhile: toggling blindly would re-enter it.
      if enteredFullScreen, window?.styleMask.contains(.fullScreen) == true {
        window?.toggleFullScreen(nil)
      }
      enteredFullScreen = false
      // The scroll view is rebuilt, so aim it at the page that was presented.
      Task { @MainActor in show(current) }
    } else {
      toolBeforePresenting = tool
      tool = .laser
      presenting = true
      enteredFullScreen = window.map { !$0.styleMask.contains(.fullScreen) } ?? false
      if enteredFullScreen { window?.toggleFullScreen(nil) }
    }
  }

  /// The pages on their scrollable canvas, with the thumbnails, the toolbar and the toolbox.
  private var scroller: some View {
    ScrollView([.horizontal, .vertical]) {
      pageStack
        .padding(contentMargin)
        // At least the viewport, so a page smaller than the window stays centered.
        .frame(
          minWidth: viewport.size.width, minHeight: viewport.size.height
        )
        .scrollTargetLayout()
    }
    // On the scroll view itself, so the pinch location is in the visible document area, the
    // coordinates anchored zooming works in, whichever sidebar is open.
    .gesture(
      MagnifyGesture()
        .onChanged { value in
          let start = pinchStartZoom ?? zoom
          pinchStartZoom = start
          setZoom(start * value.magnification, anchor: value.startLocation)
        }
        .onEnded { _ in pinchStartZoom = nil }
    )
    .background {
      ZoomGestures(
        onScroll: { delta, location in
          setZoom(Zoom.scrolled(from: zoom, delta: delta), anchor: location)
        },
        onSmartZoom: { smartZoom(at: $0) })
    }
    // Also on the scroll view, inside the sidebars' insets: the toolbox floats in the visible
    // document area and never covers the thumbnails or the outline.
    .overlay { toolboxOverlay }
    .overlay(alignment: .bottomTrailing) { pageIndicator }
    .safeAreaInset(edge: sidebarEdge, spacing: 0) {
      if showsThumbnails {
        sidebarColumn {
          ThumbnailsSidebar(
            document: document, current: current,
            onSelect: { go(to: $0) },
            onMove: { currentIndex = $0 },
            onInsert: { insertPage(at: $0) })
        }
        .background(.regularMaterial)
      }
    }
    .toolbar {
      // A group of views rather than a ForEach of items: the latter does not compile on every
      // Xcode the project builds with.
      ToolbarItemGroup {
        ForEach(toolbarLayout.layout.controls, id: \.self) { control in
          toolbarControl(control)
        }
      }
    }
  }

  /// The canvas with its layers panel, outline sidebar, ruler and scrolling state.
  ///
  /// The editor is built in stages, each its own property: one long modifier chain is too slow
  /// for the compiler to type-check on the CI runners.
  private var editorCanvas: some View {
    scroller
      .inspector(isPresented: $showsLayers) {
        LayersPanel(page: document.pages[current])
          .inspectorColumnWidth(min: 180, ideal: 220, max: 320)
      }
      .safeAreaInset(edge: sidebarEdge, spacing: 0) { sidebar }
      // After both sidebars, so the ruler sits the same way whichever sidebar is open.
      .overlay(alignment: .top) {
        if let real = realSizeZoom, zoom == real {
          RealSizeRuler(pointsPerCentimetre: RealScale.length(millimetres: 10, atZoom: real))
        }
      }
      .overlay(alignment: .bottom) {
        if textSelection != nil {
          TextSelectionBar(actions: textActions, rectangle: $textRectangle)
            .padding(.bottom, 24)
        }
      }
      .onChange(of: textRectangle) {
        // Changing the selection type picks the same drag again in the new way.
        guard let chosen = textSelection, case .drag(let a, let b, _) = chosen.pick else { return }
        pickText(on: chosen.page, .drag(a, b, rectangle: false))
      }
      .onAppear { if navigator == nil { navigator = PDFNavigator(document: document) } }
      .onChange(of: query) {
        hits = navigator?.search(query) ?? []
        selectedHit = nil
      }
      .focusedSceneValue(\.navigationActions, navigationActions)
      .scrollPosition($scrollPosition)
      .onScrollGeometryChange(for: Viewport.self) {
        Viewport($0)
      } action: { _, new in
        viewport = new
        applyOpeningZoom()
        followScroll()
      }
  }

  /// Makes the page under the middle of the window the current one, so the thumbnails, the
  /// Page menu and the layers panel act on the page being read.
  private func followScroll() {
    // A jump scrolls to the top of its page, which may leave the middle on the next one.
    guard !presenting, Date.now >= ignoresScrollUntil else { return }
    let rows = arrangement.rows(pageCount: document.pages.count)
    let sizes = document.pages.map(\.size)
    let rowHeights = rows.map { row in (row.map { sizes[$0].height }.max() ?? 0) * zoom }
    let contentHeight = rowHeights.reduce(
      Double(margin) * Double(rows.count - 1) + 2 * Double(contentMargin), +)
    let widths: [Double] = rows.map { row in
      row.reduce(0.0) { $0 + sizes[$1].width * zoom } + Double(margin) * Double(row.count - 1)
    }
    let widest = widths.max() ?? 0
    // A short document is centered in the window, so its offset says nothing about the page.
    guard layout.scrollsHorizontally || contentHeight > viewport.size.height else { return }
    let probe = CGPoint(
      x: viewport.offset.x + viewport.size.width / 2,
      y: viewport.offset.y + viewport.size.height / 2)
    guard
      let page = PageNavigation.page(
        at: probe, rows: rows, sizes: sizes, zoom: zoom, margin: Double(margin),
        outerMargin: Double(contentMargin),
        canvasWidth: max(Double(viewport.size.width), widest + 2 * Double(contentMargin)),
        horizontal: layout.scrollsHorizontally),
      page != current
    else { return }
    // Scrolling never deselects: only an explicit jump does, as a click on a page does not.
    currentIndex = page
  }

  /// The page number and count, and the zoom with a menu of preset zooms, over the canvas.
  private var pageIndicator: some View {
    HStack(spacing: 8) {
      Text("Page \(current + 1) of \(document.pages.count)")
        .accessibilityLabel("Page \(current + 1) of \(document.pages.count)")
        .allowsHitTesting(false)
      Menu("\(Int((zoom * 100).rounded())) %") {
        ForEach([0.5, 0.75, 1, 1.5, 2, 4], id: \.self) { preset in
          Button("\(Int(preset * 100)) %") { setZoom(preset) }
        }
        Divider()
        Button("Fit Width") { fitToWidth() }
        Button("Fit Page") {
          fit(metrics.fitPage(fitSize, in: viewport.size))
        }
      }
      .menuStyle(.button).buttonStyle(.plain).fixedSize()
      .accessibilityLabel("Zoom")
    }
    .font(.caption.monospacedDigit())
    .padding(.horizontal, 10).padding(.vertical, 4)
    .background(.regularMaterial, in: Capsule())
    .padding(8)
  }

  /// The canvas with the commands the menus act on in this window.
  private var editorCommands: some View {
    editorCanvas
      .focusedSceneValue(
        \.zoomActions,
        ZoomActions(
          zoomIn: { setZoom(Zoom.stepped(from: zoom, zoomingIn: true)) },
          zoomOut: { setZoom(Zoom.stepped(from: zoom, zoomingIn: false)) },
          actualSize: { setZoom(realSizeZoom ?? 1) },
          fit: { fit(metrics.fitPage(fitSize, in: viewport.size)) },
          fitWidth: { fitToWidth() }
        )
      )
      .focusedSceneValue(\.pageActions, pageActions)
      .focusedSceneValue(\.layerActions, layerActions)
      .focusedSceneValue(\.layoutActions, layoutActions)
      .focusedSceneValue(\.selectionActions, selectionActions)
      .focusedSceneValue(
        \.toolActions,
        toolActions
      )
      .focusedSceneValue(\.textActions, textActions)
      .focusedSceneValue(\.exportActions, exportActions)
      .focusedSceneValue(\.imageActions, imageActions)
      .focusedSceneValue(\.pluginTarget, PluginTarget(document: document, currentPage: current))
      .focusedSceneValue(\.toolbarActions, ToolbarActions(customize: { customizesToolbar = true }))
      .focusedSceneValue(\.showsThumbnails, $showsThumbnails)
  }

  /// The document being edited: the canvas with its panels, menus' actions and sheets.
  private var editor: some View {
    editorCommands
      .sheet(isPresented: $customizesToolbar) { ToolbarCustomizationSheet() }
      .sheet(item: $formulaRequest) { request in
        FormulaEditor(
          request: request,
          onDone: { edit in
            commit(edit, for: request)
            formulaRequest = nil
          },
          onDelete: {
            if let formula = request.formula { request.page.removeFormula(formula.id) }
            formulaRequest = nil
          },
          onCancel: { formulaRequest = nil })
      }
      .onChange(of: tool) {
        textSelection = nil
        // Another tool ends the selection, as in Xournal++: its handles would otherwise stay
        // on screen with nothing to act on them.
        if !tool.selects { clearSelections() }
      }
      .onAppear { document.undoManager = undoManager }
      .onChange(of: undoManager) { document.undoManager = undoManager }
      .onChange(of: pens) { DrawingSettingsStore.shared.styles = DrawingTool.stylesToSave(pens) }
      .background(Color(nsColor: .underPageBackgroundColor))
      #if DEBUG
        .overlay(alignment: .topTrailing) {
          if showsInputOverlay {
            InputDebugOverlay(
              sample: lastSample, strokeCount: document.pages[current].strokes.count
            )
            .padding(margin)
          }
        }
      #endif
  }

  /// The floating toolbox, when the layout shows it.
  @ViewBuilder
  private var toolboxOverlay: some View {
    if toolbarLayout.layout.showsToolbox {
      GeometryReader { proxy in
        FloatingToolbox(
          tool: $tool, placement: $toolbarLayout.layout.toolboxPlacement, container: proxy.size)
      }
    }
  }

  /// The toolbar control for one entry of the layout.
  @ViewBuilder
  private func toolbarControl(_ control: ToolbarControl) -> some View {
    switch control {
    case .thumbnails:
      Toggle("Thumbnails", systemImage: "rectangle.grid.1x2", isOn: $showsThumbnails)
        .help("Show or hide the page thumbnails")
    case .tools:
      ForEach(DrawingTool.mainTools, id: \.self) { item in
        toolToggle(item)
      }
    case .shapes:
      toolMenu(
        "Shapes", systemImage: "square.on.circle", tools: DrawingTool.shapeTools,
        help:
          "Draw a line, rectangle, ellipse, arrow, axes or spline; a spline ends on a double click"
      )
    case .selection:
      toolMenu(
        "Selection", systemImage: "selection.pin.in.out", tools: DrawingTool.selectionTools,
        help:
          "Select strokes, shapes, text, pictures and formulas by clicking them, or with a rectangle or a lasso"
      )
    case .verticalSpace:
      toolToggle(.verticalSpace)
    case .geometry:
      toolMenu(
        "Geometry", systemImage: "triangle", tools: DrawingTool.geometryTools,
        help: "Set square and compass to draw straight lines and arcs; snap to a grid or 15° steps"
      ) {
        Divider()
        Toggle("Snap to Grid", isOn: $snapsToGrid)
        Toggle("Snap to 15° Angles", isOn: $snapsAngles)
      }
    case .style:
      let page = document.pages[current]
      Button("Style", systemImage: "paintpalette") { showsStyle.toggle() }
        .disabled(
          !tool.drawsStrokes && tool != .text && tool.eraserMode == nil
            && selectedText(on: page) == nil
        )
        .help("Color, opacity, width, dashes and fill; font, size and alignment for text")
        .popover(isPresented: $showsStyle) {
          if tool == .text {
            TextStyleControls(style: $textStyle).id(styleVersion)
          } else if !tool.drawsStrokes, tool.eraserMode == nil, let box = selectedText(on: page) {
            // A selected text box is restyled in place, as Xournal++'s font button does.
            TextStyleControls(
              style: Binding(
                get: { box },
                set: { new in
                  page.restyleSelectedText {
                    $0.fontName = new.fontName
                    $0.size = new.size
                    $0.isBold = new.isBold
                    $0.isItalic = new.isItalic
                    $0.alignment = new.alignment
                    $0.color = new.color
                    $0.link = new.link
                  }
                }))
          } else {
            StyleControls(
              pen: Binding(get: { activePen }, set: { pens[styleKey] = $0 }), tool: styleKey,
              usesShapeInk: tool.isShapeLike ? $shapeInk : nil,
              applyDash: { page.setSelectionDash($0) },
              applyFill: { page.setSelectionFill($0) })
          }
        }
    case .colors:
      QuickColors(selected: quickStyleColor, choose: applyQuickColor)
    case .widths:
      QuickWidths(
        widths: QuickStyle.widths(for: quickStyleTool), selected: quickStyleWidth,
        titles: ToolSizes.titles,
        choose: applyQuickWidth)
    case .defaultTool:
      Button("Default Tool", systemImage: "arrow.uturn.backward.circle") { resetToDefaultTool() }
        .help(ToolHelp.text("Back to the default pen: thin black ink", command: .defaultTool))
    case .sidebar:
      if navigator != nil {
        Toggle("Outline and Search", systemImage: "sidebar.leading", isOn: $showsSidebar)
          .help("Show or hide the outline and search")
      }
    case .layers:
      Toggle("Layers", systemImage: "square.3.layers.3d", isOn: $showsLayers)
        .help("Show or hide the layers panel")
    case .pageLayout:
      Menu("Page Layout", systemImage: "rectangle.split.2x1") {
        LayoutCommands(actions: layoutActions)
      }
      .help("Arrange the pages in one column, in pairs, in a horizontal row or in columns")
    case .nightMode:
      Toggle("Night Mode", systemImage: "moon", isOn: $nightMode)
        .help("Invert the pages on screen; exports are not affected")
    case .presentation:
      Button("Start Presentation", systemImage: "play.rectangle") { togglePresentation() }
        .help("Show the current page alone in full screen, with the laser pointer")
    }
  }

  /// A toolbar button that selects one tool, shown pressed while it is the selected tool.
  /// Whether a tool is selected, for its toggle; the set square's toggle shows and hides the
  /// set square over the selected tool instead.
  private func toolBinding(_ item: DrawingTool) -> Binding<Bool> {
    item == .setSquare
      ? $showsSetSquare
      : Binding(get: { tool == item }, set: { if $0 { tool = item } })
  }

  private func toolToggle(_ item: DrawingTool) -> some View {
    Toggle(isOn: toolBinding(item)) {
      Label(item.title, systemImage: item.systemImage)
    }
    .toggleStyle(.button)
    .accessibilityLabel(Text(item.title))
    .help(item.help)
  }

  /// A toolbar pull-down of related tools. While one of them is selected, the button shows that
  /// tool's symbol in the accent color and VoiceOver reads it as selected, so exactly one tool
  /// looks active in the whole toolbar.
  private func toolMenu(
    _ title: LocalizedStringKey, systemImage: String, tools: [DrawingTool],
    help: LocalizedStringKey, @ViewBuilder extra: () -> some View = { EmptyView() }
  ) -> some View {
    let active = tools.first { $0 == tool }
    return Menu {
      ForEach(tools, id: \.self) { item in
        Toggle(isOn: toolBinding(item)) {
          Label(item.title, systemImage: item.systemImage)
        }
        .help(item.help)
      }
      extra()
    } label: {
      Label {
        Text(active?.title ?? title)
      } icon: {
        Image(systemName: active?.systemImage ?? systemImage)
          .foregroundStyle(active == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
          .symbolVariant(active == nil ? .none : .fill)
      }
    }
    .background {
      if active != nil {
        Capsule().fill(.tint.opacity(0.2))
      }
    }
    .accessibilityLabel(Text(title))
    .accessibilityValue(active.map { Text($0.title) } ?? Text(verbatim: ""))
    .accessibilityAddTraits(active == nil ? [] : .isSelected)
    .help(Text(help))
  }

  /// Selects the default pen with its default style.
  private func resetToDefaultTool() {
    switch DrawingSettingsStore.shared.settings.defaultTool {
    case .pen:
      tool = .pen
      pens[.pen] = .standard
    case .highlighter:
      tool = .highlighter
      pens[.highlighter] = .highlighter
    case .partialEraser:
      tool = .partialEraser
      pens[.partialEraser] = DrawingTool.eraserStyle
    case .strokeEraser:
      tool = .strokeEraser
      pens[.strokeEraser] = DrawingTool.eraserStyle
    }
  }

  /// The key under which the selected tool's style is kept: shape tools take the ink chosen
  /// for them, the other tools their own.
  private var styleKey: DrawingTool {
    tool.isShapeLike ? shapeInk : tool.styleTool
  }

  /// The tool the toolbar's colors and widths style: the selected one when it has a style,
  /// otherwise the pen.
  private var quickStyleTool: DrawingTool {
    tool.hasSize ? styleKey : .pen
  }

  /// The color the toolbar's palette shows as chosen, `nil` when the selected tool has none.
  private var quickStyleColor: [Double]? {
    if tool == .text { return textStyle.color }
    guard tool.drawsStrokes else { return nil }
    return activePen.color
  }

  /// The width the toolbar shows as chosen, `nil` when the selected tool has none.
  private var quickStyleWidth: Double? {
    tool.hasSize ? activePen.width : nil
  }

  /// Gives the selected tool and the selection a color from the toolbar's palette, keeping
  /// each one's opacity.
  private func applyQuickColor(_ color: [Double]) {
    if tool == .text {
      textStyle.color = [
        color[0], color[1], color[2], textStyle.color.count > 3 ? textStyle.color[3] : 1,
      ]
    } else if tool.drawsStrokes, styleKey != .whiteout {
      var pen = activePen
      pen.color = [color[0], color[1], color[2], pen.opacity]
      pens[styleKey] = pen
    }
    let page = document.pages[current]
    if page.hasSelection { page.recolorSelection(color) }
  }

  /// Gives the selected tool and the selected strokes a width from the toolbar.
  private func applyQuickWidth(_ width: Double) {
    if tool.hasSize {
      var pen = activePen
      pen.width = width
      pens[styleKey] = pen
    }
    let page = document.pages[current]
    if !page.selection.isEmpty { page.setSelectionWidth(width) }
  }

  /// Puts the page's selection on the system clipboard, with the files of its pictures and
  /// formulas, so it pastes into another document too.
  private func copySelection(of page: Page) {
    // Selected PDF text takes precedence: it is what the Select Text tool just picked.
    if let selected = textSelection?.selection {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(selected.text, forType: .string)
      return
    }
    if let copied = document.clipboard(of: page) { StrokePasteboard.write(copied) }
  }

  /// Puts the page's selection on the system clipboard and removes it, as one undo step.
  private func cutSelection(of page: Page) {
    guard let copied = document.clipboard(of: page) else { return }
    StrokePasteboard.write(copied)
    _ = page.cutSelection()
  }

  /// Pastes the clipboard onto the page: in place, or a little off the original when the
  /// original is still there; a picture from another app goes in the page's center, and plain
  /// text becomes a selected text box there, as in Xournal++.
  private func paste(into page: Page) {
    if let clipboard = StrokePasteboard.read() {
      clearSelections(except: page)
      document.paste(clipboard, on: page)
    } else if let data = ImageSource.image(on: .general) {
      place(data, on: page)
    } else if let text = NSPasteboard.general.string(forType: .string), !text.isEmpty {
      let box = TextBox(
        text: text, x: max((page.size.width - TextBox.defaultWidth) / 2, 0),
        y: page.size.height / 2)
      clearSelections()
      page.add(box)
      page.select([], objects: [.textBox(box.id)])
    }
  }

  /// Clears the selection of every page but one, so only one page shows a selection.
  private func clearSelections(except kept: Page? = nil) {
    for page in document.pages where page !== kept { page.clearSelection() }
  }

  /// The text box a selection holds on its own, for the Style popover.
  private func selectedText(on page: Page) -> TextBox? {
    guard page.selection.isEmpty, page.selectedObjects.count == 1,
      case .textBox(let id) = page.selectedObjects.first
    else { return nil }
    return page.textBoxes.first { $0.id == id }
  }

  /// The object selected on its own on the current page, for Edit > Link….
  private var selectedLinkable: (page: Page, object: PageObject)? {
    let page = document.pages[current]
    guard page.selection.isEmpty, page.selectedObjects.count == 1,
      let object = page.selectedObjects.first
    else { return nil }
    switch object {
    case .image, .textBox: return (page, object)
    case .formula: return nil
    }
  }

  /// Puts a formula the sheet finished on its page, or updates the one it edited.
  private func commit(_ edit: FormulaEdit, for request: FormulaRequest) {
    if let formula = request.formula {
      document.updateFormula(
        formula.id, with: edit.rendering, source: edit.source, packages: edit.packages,
        color: edit.color, fontSize: edit.fontSize, on: request.page)
    } else {
      document.insertFormula(
        edit.rendering, source: edit.source, packages: edit.packages, color: edit.color,
        fontSize: edit.fontSize, on: request.page, centeredAt: request.point)
    }
  }

  /// Puts a picture on a page and selects it, so it can be resized right away.
  ///
  /// - Parameters:
  ///   - data: The bytes of the picture.
  ///   - page: The page to put it on.
  ///   - center: Where its center goes, in page coordinates; the page's center by default.
  ///   - area: A dragged rectangle the picture fills, keeping its shape.
  private func place(
    _ data: Data, on page: Page, centeredAt center: CGPoint? = nil, fitting area: CGRect? = nil
  ) {
    guard
      let placed = document.insertImage(
        data: data, on: page, centeredAt: center, fitting: area)
    else {
      NSSound.beep()
      return
    }
    clearSelections()
    page.select([], objects: [.image(placed.id)])
  }

  /// The File menu's image commands, acting on the current page.
  private var imageActions: ImageActions {
    ImageActions(
      insert: {
        guard let data = ImageSource.chooseFile() else { return }
        place(data, on: document.pages[current])
      },
      screenshot: {
        let page = document.pages[current]
        ImageSource.captureArea { data in
          if let data { place(data, on: page) }
        }
      },
      editLink: { editLink() })
  }

  /// Asks for a link and applies it to the selected picture or text box. With nothing
  /// selected, it makes a new text box that opens the address, the equivalent of Xournal++'s
  /// link object.
  private func editLink() {
    let page = document.pages[current]
    let target = selectedLinkable
    let creating = target == nil
    var existing = ""
    switch target?.object {
    case .image(let id): existing = page.images.first { $0.id == id }?.link ?? ""
    case .textBox(let id): existing = page.textBoxes.first { $0.id == id }?.link ?? ""
    default: break
    }
    let alert = NSAlert()
    alert.messageText = String(localized: "Link")
    alert.informativeText =
      creating
      ? String(localized: "Adds text that opens the address when you ⌘-click it.")
      : String(localized: "Opens when you ⌘-click the object.")
    let address = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
    address.placeholderString = String(localized: "https://…")
    address.stringValue = existing
    let label = NSTextField(frame: NSRect(x: 0, y: 32, width: 300, height: 24))
    label.placeholderString = String(localized: "Text")
    let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: creating ? 56 : 24))
    accessory.addSubview(address)
    if creating { accessory.addSubview(label) }
    alert.accessoryView = accessory
    alert.addButton(withTitle: String(localized: creating ? "Add Link" : "Set Link"))
    alert.addButton(withTitle: String(localized: "Cancel"))
    alert.window.initialFirstResponder = creating ? label : address
    alert.present { response in
      guard response == .alertFirstButtonReturn else { return }
      let text = address.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      switch target?.object {
      case .image(let id):
        if text.isEmpty {
          page.setImageLink(nil, for: id)
        } else if !page.setImageLink(text, for: id), ObjectLink.normalized(text) == nil {
          NSSound.beep()
        }
      case .textBox:
        if text.isEmpty {
          page.restyleSelectedText(named: "Change Link") { $0.link = nil }
        } else if let url = ObjectLink.normalized(text) {
          page.restyleSelectedText(named: "Change Link") { $0.link = url }
        } else {
          NSSound.beep()
        }
      default:
        guard let url = ObjectLink.normalized(text) else {
          NSSound.beep()
          return
        }
        let shown = label.stringValue.isEmpty ? text : label.stringValue
        let box = TextBox(
          text: shown, x: max((page.size.width - TextBox.defaultWidth) / 2, 0),
          y: page.size.height / 2, color: [0.05, 0.3, 0.8, 1], link: url)
        clearSelections()
        page.add(box)
        page.select([], objects: [.textBox(box.id)])
      }
    }
  }

  /// The Edit and Arrange menus' commands, acting on the current page's selection.
  private var selectionActions: SelectionActions {
    let page = document.pages[current]
    return SelectionActions(
      hasSelection: page.hasSelection,
      hasStrokeSelection: page.hasSelection,
      duplicate: { page.duplicateSelection(offset: Self.pasteOffset) },
      reorder: { page.reorderSelection($0) },
      moveToLayer: { page.moveSelectionToLayer(up: $0) },
      recolor: { page.recolorSelection($0) },
      setWidth: { page.setSelectionWidth($0) },
      setDash: { page.setSelectionDash($0) },
      setFill: { page.setSelectionFill($0) })
  }

  /// The File menu's export and print commands.
  private var exportActions: ExportActions {
    ExportActions(
      exportPDF: { Task { await DocumentExport.savePDF(of: document) } },
      exportPNG: { Task { await DocumentExport.saveImages(of: document, format: .png) } },
      exportSVG: { Task { await DocumentExport.saveImages(of: document, format: .svg) } },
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
      mark: { kind in
        guard let chosen = textSelection else { return }
        // A highlight takes the highlighter's color and opacity, a line the pen's style, as in
        // Xournal++: the marks are strokes, so they can be erased and selected.
        let pen = kind == .highlight ? pens[.highlighter] ?? .highlighter : pens[.pen] ?? .standard
        chosen.page.add(kind.strokes(for: chosen.selection.rects, pen: pen))
        textSelection = nil
      })
  }

  /// Selects the text a click or drag picked on a page, or clears the selection.
  private func pickText(on page: Page, _ pick: TextPick?) {
    guard let pick else {
      textSelection = nil
      return
    }
    let found: PDFTextSelection?
    switch pick {
    case .drag(let start, let end, let option):
      found = document.selectText(
        on: page, from: start, to: end,
        rectangle: TextPick.takesRectangle(option: option, switchOn: textRectangle))
    case .unit(let point, let unit):
      found = document.selectText(on: page, at: point, unit: unit)
    }
    textSelection = found.map { PageTextSelection(page: page, selection: $0, pick: pick) }
  }

  /// The outline and search sidebar, when shown.
  @ViewBuilder private var sidebar: some View {
    if showsSidebar, let navigator {
      sidebarColumn {
        PDFSidebar(
          navigator: navigator, mode: $sidebarMode, query: $query,
          searchFocused: $searchFocused, hits: hits, selectedHit: selectedHit,
          onOpenPage: { go(to: $0) }, onOpenHit: openHit)
      }
    }
  }

  /// The window edge the thumbnails and outline sidebars sit on, as Xournal++'s sidebar
  /// position setting.
  private var sidebarEdge: HorizontalEdge { sidebarsOnRight ? .trailing : .leading }

  /// A sidebar with its divider on the side facing the pages.
  private func sidebarColumn(@ViewBuilder _ content: () -> some View) -> some View {
    HStack(spacing: 0) {
      if sidebarsOnRight { Divider() }
      content()
      if !sidebarsOnRight { Divider() }
    }
  }

  /// The Go menu's commands.
  private var navigationActions: NavigationActions {
    NavigationActions(
      back: goBack, canGoBack: history.canGoBack(among: document.pages.map(\.id)),
      forward: goForward, canGoForward: history.canGoForward(among: document.pages.map(\.id)),
      nextAnnotatedPage: { showAnnotatedPage(forward: true) },
      previousAnnotatedPage: { showAnnotatedPage(forward: false) },
      canGoNextAnnotated: annotatedPage(forward: true) != nil,
      canGoPreviousAnnotated: annotatedPage(forward: false) != nil,
      // Stepping a page is not a jump: Back returns from links and Go to Page, not each step.
      previousPage: { show(current - 1) }, nextPage: { show(current + 1) },
      firstPage: { go(to: 0) }, lastPage: { go(to: document.pages.count - 1) },
      goToPage: askForPage,
      canGoPrevious: current > 0, canGoNext: current < document.pages.count - 1,
      find: {
        showsSidebar = true
        sidebarMode = .search
        searchFocused = true
      },
      findNext: { stepHit(forward: true) }, findPrevious: { stepHit(forward: false) },
      hasHits: !hits.isEmpty,
      hasPDF: navigator != nil)
  }

  /// One page of the canvas, wired to the document, with its number below.
  private func pageView(
    at index: Int, page: Page, zoom zoomOverride: Double? = nil, numbered: Bool = true
  ) -> some View {
    PageView(
      size: page.size, background: page.background, pdfPage: document.pdfPage(of: page),
      links: navigator?.links(onPage: index) ?? [],
      matches: hits.filter { $0.page == index }.flatMap(\.rects),
      onLink: follow,
      zoom: zoomOverride ?? zoom, inverted: nightMode,
      // A hidden active layer shows nothing, so the eraser has nothing to touch in it.
      strokes: page.activeLayer.isVisible ? page.strokes : [],
      strokesBelow: page.visibleStrokesBelow, strokesAbove: page.visibleStrokesAbove,
      layers: page.layers, selection: page.selection, selectedObjects: page.selectedObjects,
      tool: tool, pen: activePen, penToolStyle: pens[.pen] ?? .standard,
      eraserDiameter: (tool.eraserMode == nil ? pens[.partialEraser] : activePen)?.width
        ?? ToolSizes.defaultEraser,
      onPaletteColor: { index in
        let swatches = PaletteStore.shared.swatches
        if swatches.indices.contains(index) {
          applyQuickColor(swatches[index].color)
        }
      },
      onStepPage: { step in
        if document.pages.indices.contains(current + step) { show(current + step) }
      },
      snapsToGrid: snapsToGrid, snapsAngles: snapsAngles, showsSetSquare: showsSetSquare,
      // Any press makes this the current page, whatever the tool, so the page and layer
      // commands act on the page last worked on.
      onPress: { if index != currentIndex { currentIndex = index } },
      isCurrentPage: index == current,
      highlights: page.highlights,
      textBoxes: page.textBoxes, textStyle: textStyle,
      onTextCommit: { page.commitText($0, replacing: $1) },
      onTextPreview: { page.previewTextBox($0) },
      onTextEditStart: { box in
        textStyle = box
        styleVersion += 1
      },
      images: page.images, imageSource: document.image(named:),
      onChangeImage: { page.setImageRect($1, for: $0) },
      onDropImage: { place($0, on: page, centeredAt: $1) },
      formulas: page.formulas, formulaSource: document.formulaPage(named:),
      onFormulaTap: { id, point in
        formulaRequest = FormulaRequest(
          page: page, formula: page.formulas.first { $0.id == id }, point: point,
          color: textStyle.color)
      },
      textSelection: textSelection?.page === page ? textSelection?.selection.rects ?? [] : [],
      onSelectText: { pickText(on: page, $0) },
      onSample: recordSample,
      onStroke: {
        page.add($0)
        addPageAfterDrawingOnLast(page)
      }, onReplaceStrokes: { page.add($1, replacing: $0) },
      onEraseStart: { page.beginErasure() },
      onErase: { page.erase(leaving: $0) }, onEraseEnd: { page.endErasure() },
      onSelect: { strokes, objects, extending in
        clearSelections(except: page)
        page.select(strokes, objects: objects, extending: extending)
      },
      onDelete: { page.deleteSelection() },
      onCut: { cutSelection(of: page) },
      onDuplicate: { page.duplicateSelection(offset: Self.pasteOffset) },
      onReorder: { page.reorderSelection($0) },
      onMoveToLayer: { page.moveSelectionToLayer(up: $0) },
      onSelectAll: {
        clearSelections(except: page)
        page.selectAll()
      },
      onImageTool: { point, area in
        guard let data = ImageSource.chooseFile() else { return }
        place(data, on: page, centeredAt: point, fitting: area)
      },
      onInsertSpace: { document.insertSpace(at: $0, amount: $1, onPage: index, above: $2) },
      onTransform: {
        page.apply($0, preservesLineWidth: DrawingSettingsStore.shared.settings.preservesLineWidth)
      },
      onCopy: { copySelection(of: page) }, onPaste: { paste(into: page) }
    )
    .overlay(alignment: .bottom) {
      if numbered {
        Text("\(index + 1)")
          .font(.caption).foregroundStyle(.secondary)
          .offset(y: 18)
          .accessibilityHidden(true)
      }
    }
  }

  /// Scrolls a page to the top of the window and makes it the current page.
  private func show(_ index: Int) {
    guard document.pages.indices.contains(index) else { return }
    if index != current { clearSelections() }
    currentIndex = index
    ignoresScrollUntil = Date.now.addingTimeInterval(0.6)
    // Scroll targets are the lazy stack's children: the pages in the horizontal strip, the rows
    // otherwise, so a page that was never built can still be reached.
    let id = document.pages[index].id
    if layout.scrollsHorizontally {
      scrollPosition.scrollTo(id: id, anchor: .topLeading)
    } else if let row = arrangement.rows(pageCount: document.pages.count).first(where: {
      $0.contains(index)
    }) {
      scrollPosition.scrollTo(id: row, anchor: .top)
      // A wide row is centered sideways, which can leave the page off screen; once the row
      // is built, aim at the page itself.
      if row.count > 1 {
        Task { @MainActor in scrollPosition.scrollTo(id: id, anchor: .topLeading) }
      }
    }
  }

  /// Jumps to a page, remembering the one left so Back returns to it.
  private func go(to index: Int) {
    guard document.pages.indices.contains(index) else { return }
    history.record(leaving: document.pages[current].id, for: document.pages[index].id)
    show(index)
  }

  /// Asks for a page number and jumps to that page.
  private func askForPage() {
    let alert = NSAlert()
    alert.messageText = String(localized: "Go to Page")
    alert.informativeText = String(
      format: String(localized: "Enter a page number from 1 to %lld."), document.pages.count)
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 120, height: 24))
    field.stringValue = "\(current + 1)"
    alert.accessoryView = field
    alert.addButton(withTitle: String(localized: "Go"))
    alert.addButton(withTitle: String(localized: "Cancel"))
    alert.window.initialFirstResponder = field
    alert.present { response in
      guard response == .alertFirstButtonReturn else { return }
      let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      guard let number = Int(text), document.pages.indices.contains(number - 1) else {
        NSSound.beep()
        return
      }
      go(to: number - 1)
    }
  }

  /// Returns to the page the last jump came from, wherever it is now; deleted pages are skipped.
  private func goBack() {
    if let index = history.goBack(among: document.pages.map(\.id), from: document.pages[current].id)
    {
      show(index)
    }
  }

  /// Returns to the page Back came from.
  private func goForward() {
    if let index = history.goForward(
      among: document.pages.map(\.id), from: document.pages[current].id)
    {
      show(index)
    }
  }

  /// The nearest page with something on it before or after the current one.
  private func annotatedPage(forward: Bool) -> Int? {
    PageNavigation.annotatedPage(
      from: current, annotated: document.pages.map(\.hasSelectableContent), forward: forward)
  }

  /// Steps to the nearest annotated page; stepping is not a jump, so Back does not record it.
  private func showAnnotatedPage(forward: Bool) {
    if let index = annotatedPage(forward: forward) { show(index) }
  }

  /// Follows a clicked link: to a page of the document, or to a URL in the default app.
  private func follow(_ target: PDFLinkTarget) {
    switch target {
    case .page(let index): go(to: index)
    case .url(let url): NSWorkspace.shared.open(url)
    }
  }

  /// Shows the next or the previous search result, wrapping around at either end.
  private func stepHit(forward: Bool) {
    guard !hits.isEmpty else { return }
    let count = hits.count
    let step = forward ? 1 : count - 1
    let next = selectedHit.map { ($0 + step) % count } ?? (forward ? 0 : count - 1)
    openHit(next)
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
      add: { insertPage(at: current + 1) },
      addBefore: { insertPage(at: current) },
      addAtEnd: { insertPage(at: document.pages.count) },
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
      setPaperOnAllPages: { document.setBackgroundOnAllPages($0) },
      pageSize: document.pages[current].size,
      setPageSize: { document.pages[current].setSize($0) },
      makeTemplate: { document.pages[current].template(named: $0) },
      applyTemplate: { document.pages[current].apply($0) },
      appendPDF: { DocumentExport.appendPDF(to: document) },
      canDelete: document.pages.count > 1,
      canMoveUp: current > 0,
      canMoveDown: current < document.pages.count - 1
    )
  }

  /// Appends an empty page after drawing on the last one, when the setting asks for it; the
  /// view stays where it is.
  private func addPageAfterDrawingOnLast(_ page: Page) {
    guard GeneralSettingsStore.shared.settings.autoAddsLastPage,
      page === document.pages.last
    else { return }
    let shown = currentIndex
    insertPage(at: document.pages.count)
    currentIndex = shown
  }

  /// Inserts a new page at a position and shows it. Without a chosen default template, the new
  /// page keeps the paper format of the page before it.
  private func insertPage(at index: Int) {
    if pageTemplates.defaultID == nil {
      document.insertPage(at: index)
    } else {
      document.addPage(template: pageTemplates.defaultTemplate, at: index)
    }
    currentIndex = min(max(index, 0), document.pages.count - 1)
  }

  /// The Layer menu's commands, acting on the current page.
  private var layerActions: LayerActions {
    let page = document.pages[current]
    return LayerActions(
      layers: page.layers, activeID: page.activeLayerID,
      activate: { page.setActiveLayer($0) },
      add: { page.addLayer() },
      addBelow: { page.addLayer(below: true) },
      delete: { page.removeLayer(page.activeLayerID) },
      duplicate: { page.duplicateLayer(page.activeLayerID) },
      moveUp: { page.moveLayer(page.activeLayerID, up: true) },
      moveDown: { page.moveLayer(page.activeLayerID, up: false) },
      mergeDown: { page.mergeLayerDown(page.activeLayerID) },
      showAll: { page.setAllLayersVisible(true) },
      hideAll: { page.setAllLayersVisible(false) },
      next: { page.activateLayer(offsetBy: 1) },
      previous: { page.activateLayer(offsetBy: -1) },
      top: { page.activateLayer(offsetBy: page.layers.count) },
      rename: { askForLayerName(on: page) })
  }

  /// Asks for a new name for the active layer of a page, as Xournal++'s Rename Layer does.
  private func askForLayerName(on page: Page) {
    let id = page.activeLayerID
    let alert = NSAlert()
    alert.messageText = String(localized: "Rename Layer")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
    field.stringValue = page.layers.first { $0.id == id }?.name ?? ""
    alert.accessoryView = field
    alert.addButton(withTitle: String(localized: "Rename"))
    alert.addButton(withTitle: String(localized: "Cancel"))
    alert.window.initialFirstResponder = field
    alert.present { response in
      guard response == .alertFirstButtonReturn else { return }
      page.renameLayer(field.stringValue, for: id)
    }
  }

  /// Zooms so the current row of pages fills the window's width, as Xournal++'s fit does.
  private func fitToWidth() {
    fit(metrics.fitWidth(fitSize.width, in: viewport.size))
  }

  /// Applies the opening zoom the first time the window has a size.
  private func applyOpeningZoom() {
    guard !appliedOpeningZoom, viewport.size.width > 0 else { return }
    appliedOpeningZoom = true
    switch openingZoom {
    case .actualSize: break
    case .fitWidth: fitToWidth()
    case .fitPage: fit(metrics.fitPage(fitSize, in: viewport.size))
    }
  }

  /// Toggles between the width fit and the real size under the pointer, as a two-finger
  /// double tap does in Preview.
  private func smartZoom(at location: CGPoint) {
    let width = metrics.fitWidth(fitSize.width, in: viewport.size)
    if abs(zoom - width) < 0.01 {
      setZoom(realSizeZoom ?? 1, anchor: location)
    } else {
      fit(width)
    }
  }

  /// Applies a fit zoom, then brings the current page into view: with extra scroll space the
  /// anchored scroll alone could leave the window on the empty room around the pages.
  private func fit(_ requested: Double) {
    setZoom(requested)
    if metrics.extraScroll > 0 { show(current) }
  }

  /// Sets the zoom and scrolls so the point under `anchor` (the viewport center by default)
  /// stays where it was.
  private func setZoom(_ requested: Double, anchor: CGPoint? = nil) {
    let new = Zoom.clamped(requested)
    guard new != zoom else { return }
    let fixed = anchor ?? CGPoint(x: viewport.size.width / 2, y: viewport.size.height / 2)
    let offset = Zoom.offset(
      keeping: fixed, from: viewport.offset, page: pageSize, in: viewport.size,
      margin: contentMargin, oldZoom: zoom, newZoom: new)
    zoom = new
    scrollPosition.scrollTo(point: offset)
  }

  /// The style of the selected tool's strokes.
  private var activePen: Pen { pens[styleKey] ?? .standard }

  /// The Tools menu's commands; its Size and Line Style act on the tool the toolbar styles.
  private var toolActions: ToolActions {
    let styled = quickStyleTool
    return ToolActions(
      tool: $tool, showsSetSquare: $showsSetSquare, resetToDefault: resetToDefaultTool,
      styleTool: styled,
      pen: Binding(get: { pens[styled] ?? .standard }, set: { pens[styled] = $0 }),
      applyDash: { document.pages[current].setSelectionDash($0) })
  }

  private func recordSample(_ sample: InputSample) {
    // Only the debug overlay reads samples: release builds skip the per-event view update.
    #if DEBUG
      if showsInputOverlay { lastSample = sample }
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
  /// Whether the page is shown inverted (night mode); exports never are.
  var inverted = false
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
  /// The selected text boxes, pictures and formulas.
  var selectedObjects: Set<PageObject> = []
  /// The selected tool.
  var tool: DrawingTool = .pen
  /// The style of the strokes drawn by the selected tool.
  var pen: Pen = .standard
  /// The pen tool's style, for a button assigned to the pen while another tool is selected.
  var penToolStyle: Pen = .standard
  /// The diameter of the selected eraser's tip, in points.
  var eraserDiameter = ToolSizes.defaultEraser
  /// Called with the index of a palette color when its number key is pressed.
  var onPaletteColor: (Int) -> Void = { _ in }
  /// Called with -1 or 1 when Shift-Up or Shift-Down asks for the previous or next page.
  var onStepPage: (Int) -> Void = { _ in }
  /// Whether shape endpoints snap to the grid.
  var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps.
  var snapsAngles = false
  /// Whether the set square is laid on the current page.
  var showsSetSquare = false
  /// Called when the pointer or the pen presses on the page, whatever the tool.
  var onPress: () -> Void = {}
  /// Whether this is the current page, the only one showing the set square and the compass.
  var isCurrentPage = true
  /// The highlights over the page's text.
  var highlights: [Highlight] = []
  /// The text boxes of the page.
  var textBoxes: [TextBox] = []
  /// The style of new text boxes.
  var textStyle = TextBox(x: 0, y: 0)
  /// Called with a text box once its editing ends.
  var onTextCommit: (TextBox, TextBox?) -> Void = { _, _ in }
  /// Called as the text is typed.
  var onTextPreview: (TextBox) -> Void = { _ in }
  /// Called with the box when an edit starts, so the style controls show its values.
  var onTextEditStart: (TextBox) -> Void = { _ in }
  /// The pictures on the page.
  var images: [PageImage] = []
  /// Finds the decoded picture of an attachment name.
  var imageSource: (String) -> CGImage? = { _ in nil }
  /// Called with a picture and the rectangle a drag moved or resized it to.
  var onChangeImage: (PageImage.ID, CGRect) -> Void = { _, _ in }
  /// Called with the bytes of a picture dropped on the page and the drop position.
  var onDropImage: (Data, CGPoint) -> Void = { _, _ in }
  /// The LaTeX formulas on the page.
  var formulas: [PageFormula] = []
  /// Finds the cached PDF page of a formula's attachment name.
  var formulaSource: (String) -> CGPDFPage? = { _ in nil }
  /// Called with the formula a click with the LaTeX tool hit, `nil` for empty paper, and the
  /// position of the click.
  var onFormulaTap: (PageFormula.ID?, CGPoint) -> Void = { _, _ in }
  /// The areas of the selected text.
  var textSelection: [CGRect] = []
  /// Called as a text selection drag moves, `nil` when a click cleared the selection.
  var onSelectText: (TextPick?) -> Void = { _ in }
  /// Called for every input sample of the stroke being drawn.
  var onSample: (InputSample) -> Void = { _ in }
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void = { _ in }
  /// Called with a recognized stroke and the earlier strokes it replaces.
  var onReplaceStrokes: ([Stroke], Stroke) -> Void = { _, _ in }
  /// Called when an eraser gesture starts.
  var onEraseStart: () -> Void = {}
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }
  /// Called when the eraser gesture ends.
  var onEraseEnd: () -> Void = {}
  /// Called with the strokes and objects a selection gesture picked and whether to extend the
  /// selection.
  var onSelect: (Set<StrokeReference>, Set<PageObject>, Bool) -> Void = { _, _, _ in }
  /// Called when Delete, Backspace or Edit > Delete removes the selection.
  var onDelete: () -> Void = {}
  /// Called when Edit > Cut cuts the selection.
  var onCut: () -> Void = {}
  /// Called when the context menu duplicates the selection.
  var onDuplicate: () -> Void = {}
  /// Called when the context menu changes the drawing order of the selection.
  var onReorder: (ZOrderMove) -> Void = { _ in }
  /// Called when the context menu moves the selection to the layer above (`true`) or below.
  var onMoveToLayer: (Bool) -> Void = { _ in }
  /// Called when Edit > Select All selects everything on the page.
  var onSelectAll: () -> Void = {}
  /// Called with the position of a click with the image tool.
  var onImageTool: (CGPoint, CGRect?) -> Void = { _, _ in }
  /// Called with the height where a space gesture started and the distance dragged down.
  var onInsertSpace: (Double, Double, Bool) -> Void = { _, _, _ in }
  /// Called with the edit a handle or body drag of the selection produced.
  var onTransform: (SelectionEdit) -> Void = { _ in }
  /// Called when the Edit menu copies the selection.
  var onCopy: () -> Void = {}
  /// Called when the Edit menu pastes the clipboard.
  var onPaste: () -> Void = {}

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
          pdfPage: pdfPage,
          strokes: strokes,
          strokesBelow: strokesBelow, strokesAbove: strokesAbove,
          layers: layers, selection: selection, selectedObjects: selectedObjects,
          tool: tool, pen: pen, penToolStyle: penToolStyle, eraserDiameter: eraserDiameter,
          onPaletteColor: onPaletteColor, onStepPage: onStepPage, snapsToGrid: snapsToGrid,
          snapsAngles: snapsAngles, showsSetSquare: showsSetSquare, onPress: onPress,
          isCurrentPage: isCurrentPage,
          highlights: highlights, textBoxes: textBoxes, textStyle: textStyle,
          onTextCommit: onTextCommit, onTextPreview: onTextPreview,
          onTextEditStart: onTextEditStart, textSelection: textSelection,
          onSelectText: onSelectText, links: links, matches: matches,
          onLink: onLink, onSample: onSample, onStroke: onStroke,
          onReplaceStrokes: onReplaceStrokes, onErase: onErase,
          onEraseStart: onEraseStart, onEraseEnd: onEraseEnd, onSelect: onSelect,
          onDelete: onDelete, onCut: onCut, onDuplicate: onDuplicate,
          onReorder: onReorder, onMoveToLayer: onMoveToLayer, onSelectAll: onSelectAll,
          onImageTool: onImageTool,
          onInsertSpace: onInsertSpace, onTransform: onTransform, onCopy: onCopy,
          onPaste: onPaste, images: images, imageSource: imageSource,
          onChangeImage: onChangeImage, onDropImage: onDropImage,
          formulas: formulas, formulaSource: formulaSource, onFormulaTap: onFormulaTap)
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
  var fitWidth: () -> Void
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
  var addBefore: () -> Void
  var addAtEnd: () -> Void
  var duplicate: () -> Void
  var delete: () -> Void
  var moveUp: () -> Void
  var moveDown: () -> Void
  var paper: PageBackground
  var setPaper: (PageBackground) -> Void
  var setPaperOnAllPages: (PageBackground) -> Void
  var pageSize: PageSize
  var setPageSize: (PageSize) -> Void
  var makeTemplate: (String) -> PageTemplate
  var applyTemplate: (PageTemplate) -> Void
  var appendPDF: () -> Void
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
struct NightMode: ViewModifier {
  let isOn: Bool

  func body(content: Content) -> some View {
    if isOn {
      let settings = GeneralSettingsStore.shared.settings
      // Inversion makes the paper black and the ink white; the steps of `NightRecolor` then map
      // black to the paper color and white to the ink color, whichever is lighter.
      let recolor = NightRecolor(paper: settings.nightPaper, ink: settings.nightInk)
      content.colorInvert()
        .colorMultiply(Self.color(recolor.multiply))
        .overlay(Self.color(recolor.difference).blendMode(.difference).allowsHitTesting(false))
        .overlay(Self.color(recolor.add).blendMode(.plusLighter).allowsHitTesting(false))
        .compositingGroup()
    } else {
      content
    }
  }

  private static func color(_ c: [Double]) -> Color {
    Color(.sRGB, red: c[0], green: c[1], blue: c[2])
  }
}

/// The page layout of the focused document window, driven by the View menu.
struct LayoutActions {
  var arrangement: PageArrangement
  var set: (PageArrangement) -> Void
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

/// The floating toolbox shown over the page while text is selected: copy, mark and the
/// selection type, as Xournal++'s toolbox does.
private struct TextSelectionBar: View {
  var actions: TextActions
  @Binding var rectangle: Bool

  var body: some View {
    HStack(spacing: 4) {
      Button("Copy", systemImage: "doc.on.doc", action: actions.copy)
      Divider().frame(height: 16)
      Button("Highlight", systemImage: "highlighter") { actions.mark(.highlight) }
      Button("Underline", systemImage: "underline") { actions.mark(.underline) }
      Button("Strike Through", systemImage: "strikethrough") { actions.mark(.strikethrough) }
      Divider().frame(height: 16)
      Picker("Selection", selection: $rectangle) {
        Image(systemName: "text.alignleft").tag(false).help("Select text in reading order")
        Image(systemName: "rectangle.dashed").tag(true).help("Select text in a rectangle")
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .frame(width: 70)
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.borderless)
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(.regularMaterial, in: Capsule())
    .shadow(radius: 4, y: 1)
  }
}

/// The text commands of the focused document window, called by the Edit menu.
struct TextActions {
  var hasSelection: Bool
  var copy: () -> Void
  var mark: (TextMarkup) -> Void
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
  var forward: () -> Void
  var canGoForward: Bool
  var nextAnnotatedPage: () -> Void
  var previousAnnotatedPage: () -> Void
  var canGoNextAnnotated: Bool
  var canGoPreviousAnnotated: Bool
  var previousPage: () -> Void
  var nextPage: () -> Void
  var firstPage: () -> Void
  var lastPage: () -> Void
  var goToPage: () -> Void
  var canGoPrevious: Bool
  var canGoNext: Bool
  var find: () -> Void
  var findNext: () -> Void
  var findPrevious: () -> Void
  var hasHits: Bool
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

private struct ShowsThumbnailsKey: FocusedValueKey {
  typealias Value = Binding<Bool>
}

extension FocusedValues {
  /// Whether the focused window shows its thumbnails sidebar, `nil` when no document is focused.
  var showsThumbnails: Binding<Bool>? {
    get { self[ShowsThumbnailsKey.self] }
    set { self[ShowsThumbnailsKey.self] = newValue }
  }
}

/// The layer commands of the focused document window, called by the Layer menu.
struct LayerActions {
  var layers: [Layer]
  var activeID: Layer.ID
  var activate: (Layer.ID) -> Void
  var add: () -> Void
  var addBelow: () -> Void
  var delete: () -> Void
  var duplicate: () -> Void
  var moveUp: () -> Void
  var moveDown: () -> Void
  var mergeDown: () -> Void
  var showAll: () -> Void
  var hideAll: () -> Void
  var next: () -> Void
  var previous: () -> Void
  var top: () -> Void
  /// Asks for a new name for the active layer.
  var rename: () -> Void

  /// The position of the active layer, 0 being the bottom.
  var activeIndex: Int { layers.firstIndex { $0.id == activeID } ?? layers.count - 1 }
}

private struct LayerActionsKey: FocusedValueKey {
  typealias Value = LayerActions
}

extension FocusedValues {
  /// The focused window's layer commands, `nil` when no document is focused.
  var layerActions: LayerActions? {
    get { self[LayerActionsKey.self] }
    set { self[LayerActionsKey.self] = newValue }
  }
}
