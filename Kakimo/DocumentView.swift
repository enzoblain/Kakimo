import AppKit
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
  /// The selected picture and the page it is on; selecting strokes or another page clears it.
  @State private var selectedImage: (page: Page, id: PageImage.ID)?
  /// The formula the LaTeX sheet is open for, `nil` when it is closed.
  @State private var formulaRequest: FormulaRequest?
  /// The window's undo manager, which the Edit menu's Undo and Redo drive.
  @Environment(\.undoManager) private var undoManager
  /// The selected tool.
  @State private var tool: DrawingTool = .pen
  /// Whether the thumbnails sidebar is shown.
  @State private var showsThumbnails = false
  /// The style of each drawing tool, kept apart so switching tools keeps their settings.
  @State private var pens: [DrawingTool: Pen] = [
    .pen: .standard, .highlighter: .highlighter, .whiteout: .whiteout,
  ]
  /// The font, size, alignment and color of text boxes.
  @State private var textStyle = TextBox(x: 0, y: 0)
  /// Changes when editing starts on a box, so the style popover shows that box's values.
  @State private var styleVersion = 0
  /// Whether shape endpoints snap to the grid.
  @State private var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps.
  @State private var snapsAngles = false
  /// Whether the style popover is open.
  @State private var showsStyle = false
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
  /// How the pages are arranged on the canvas.
  @State private var layout: PageLayout = .single
  /// The scroll offset and visible size, tracked for anchored zooming.
  @State private var viewport = Viewport()
  /// Whether pages are shown inverted.
  @AppStorage(DisplayDefaults.nightMode) private var nightMode = false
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

  /// Every page, in the chosen layout.
  @ViewBuilder private var pageStack: some View {
    // Lazy: only the pages near the viewport are built, which keeps a 200-page PDF smooth.
    if layout.scrollsHorizontally {
      LazyHStack(alignment: .top, spacing: margin) {
        ForEach(Array(document.pages.enumerated()), id: \.element.id) { index, page in
          pageView(at: index, page: page)
        }
      }
    } else {
      LazyVStack(spacing: margin) {
        ForEach(layout.rows(pageCount: document.pages.count), id: \.self) { row in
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
        .padding(margin)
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
    // Also on the scroll view, inside the sidebars' insets: the toolbox floats in the visible
    // document area and never covers the thumbnails or the outline.
    .overlay { toolboxOverlay }
    .safeAreaInset(edge: .leading, spacing: 0) {
      if showsThumbnails {
        HStack(spacing: 0) {
          ThumbnailsSidebar(
            document: document, current: current,
            onSelect: { go(to: $0) },
            onMove: { currentIndex = $0 })
          Divider()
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

  /// The document being edited: the canvas with its panels, menus' actions and sheets.
  private var editor: some View {
    scroller
      .inspector(isPresented: $showsLayers) {
        LayersPanel(page: document.pages[current])
          .inspectorColumnWidth(min: 180, ideal: 220, max: 320)
      }
      .safeAreaInset(edge: .leading, spacing: 0) { sidebar }
      // After both sidebars, so the ruler sits the same way whichever sidebar is open.
      .overlay(alignment: .top) {
        if let real = realSizeZoom, zoom == real {
          RealSizeRuler(pointsPerCentimetre: RealScale.length(millimetres: 10, atZoom: real))
        }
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
      }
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
      .focusedSceneValue(\.selectionActions, selectionActions)
      .focusedSceneValue(\.textActions, textActions)
      .focusedSceneValue(\.exportActions, exportActions)
      .focusedSceneValue(\.imageActions, imageActions)
      .focusedSceneValue(\.pluginTarget, PluginTarget(document: document, currentPage: current))
      .focusedSceneValue(\.toolbarActions, ToolbarActions(customize: { customizesToolbar = true }))
      .focusedSceneValue(\.showsThumbnails, $showsThumbnails)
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
      Picker("Tool", selection: $tool) {
        Label("Pen", systemImage: "pencil.tip").tag(DrawingTool.pen)
        Label("Eraser", systemImage: "eraser").tag(DrawingTool.partialEraser)
        Label("Stroke Eraser", systemImage: "eraser.line.dashed").tag(DrawingTool.strokeEraser)
        Label("Highlighter", systemImage: "highlighter").tag(DrawingTool.highlighter)
        Label("Whiteout", systemImage: "square.fill").tag(DrawingTool.whiteout)
        Label("Laser Pointer", systemImage: "dot.radiowaves.left.and.right")
          .tag(DrawingTool.laser)
        Label("Select Text", systemImage: "text.cursor").tag(DrawingTool.selectText)
        Label("Text", systemImage: "textformat").tag(DrawingTool.text)
        Label("Formula", systemImage: "function").tag(DrawingTool.latex)
        Label("Hand", systemImage: "hand.point.up").tag(DrawingTool.hand)
      }
      .pickerStyle(.segmented)
      .help(
        "Choose a drawing tool, an eraser, the laser pointer, text selection, text boxes or the hand, which follows links"
      )
    case .shapes:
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
    case .selection:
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
    case .verticalSpace:
      Toggle(
        "Vertical Space", systemImage: "arrow.up.and.down.text.horizontal",
        isOn: Binding(
          get: { tool == .verticalSpace },
          set: { tool = $0 ? .verticalSpace : .pen })
      )
      .help("Drag down from a height of the page to push everything below it down")
    case .geometry:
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
    case .style:
      Button("Style", systemImage: "paintpalette") { showsStyle.toggle() }
        .disabled(!tool.drawsStrokes && tool != .text)
        .help("Color, opacity, width, dashes and fill; font, size and alignment for text")
        .popover(isPresented: $showsStyle) {
          if tool == .text {
            TextStyleControls(style: $textStyle).id(styleVersion)
          } else {
            StyleControls(
              pen: Binding(get: { activePen }, set: { pens[tool.styleTool] = $0 }), tool: tool)
          }
        }
    case .defaultTool:
      Button("Default Tool", systemImage: "arrow.uturn.backward.circle") {
        tool = .pen
        pens[.pen] = .standard
      }
      .help("Back to the default pen: thin black ink")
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
        LayoutCommands(actions: LayoutActions(layout: layout, setLayout: { layout = $0 }))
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

  /// Puts the page's selected strokes on the system clipboard.
  private func copySelection(of page: Page) {
    if let copied = page.copySelection() { StrokePasteboard.write(copied) }
  }

  /// Pastes the strokes on the system clipboard onto the page, a little off the original.
  private func paste(into page: Page) {
    if let clipboard = StrokePasteboard.read() {
      page.paste(clipboard, dx: Self.pasteOffset, dy: Self.pasteOffset)
    } else if let data = ImageSource.image(on: .general) {
      place(data, on: page)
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
  private func place(_ data: Data, on page: Page, centeredAt center: CGPoint? = nil) {
    guard let placed = document.insertImage(data: data, on: page, centeredAt: center) else {
      NSSound.beep()
      return
    }
    page.clearSelection()
    selectedImage = (page, placed.id)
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
      editLink: selectedImage.map { selected in { editLink(of: selected.id, on: selected.page) } })
  }

  /// Asks for the address a picture opens; an empty answer removes the link.
  private func editLink(of id: PageImage.ID, on page: Page) {
    let alert = NSAlert()
    alert.messageText = String(localized: "Link")
    alert.informativeText = String(localized: "Opens when you ⌘-click the picture.")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
    field.placeholderString = String(localized: "https://…")
    field.stringValue = page.images.first { $0.id == id }?.link ?? ""
    alert.accessoryView = field
    alert.addButton(withTitle: String(localized: "Set Link"))
    alert.addButton(withTitle: String(localized: "Cancel"))
    alert.window.initialFirstResponder = field
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty {
      page.setImageLink(nil, for: id)
    } else if !page.setImageLink(text, for: id), ObjectLink.normalized(text) == nil {
      NSSound.beep()
    }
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
      back: goBack, canGoBack: history.canGoBack(among: document.pages.map(\.id)),
      find: {
        showsSidebar = true
        sidebarMode = .search
        searchFocused = true
      },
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
      layers: page.layers, selection: page.selection,
      tool: tool, pen: activePen, penToolStyle: pens[.pen] ?? .standard,
      snapsToGrid: snapsToGrid, snapsAngles: snapsAngles,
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
      selectedImage: selectedImage?.page === page ? selectedImage?.id : nil,
      onSelectImage: { id in selectedImage = id.map { (page, $0) } },
      onChangeImage: { page.setImageRect($1, for: $0) },
      onDeleteImage: {
        page.removeImage($0)
        selectedImage = nil
      },
      onDropImage: { place($0, on: page, centeredAt: $1) },
      formulas: page.formulas, formulaSource: document.formulaPage(named:),
      onFormulaTap: { id, point in
        formulaRequest = FormulaRequest(
          page: page, formula: page.formulas.first { $0.id == id }, point: point,
          color: textStyle.color)
      },
      textSelection: textSelection?.page === page ? textSelection?.selection.rects ?? [] : [],
      onSelectText: { drag in
        guard let drag else {
          textSelection = nil
          return
        }
        textSelection = document.selectText(on: page, from: drag.0, to: drag.1)
          .map { PageTextSelection(page: page, selection: $0) }
      },
      onSample: recordSample,
      onStroke: { page.add($0) }, onEraseStart: { page.beginErasure() },
      onErase: { page.erase(leaving: $0) }, onEraseEnd: { page.endErasure() },
      onSelect: { page.select($0, extending: $1) },
      onInsertSpace: { document.insertSpace(at: $0, amount: $1, onPage: index) },
      onTransform: { page.apply($0) },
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
    currentIndex = index
    // Scroll targets are the lazy stack's children: the pages in the horizontal strip, the rows
    // otherwise, so a page that was never built can still be reached.
    let id = document.pages[index].id
    if layout.scrollsHorizontally {
      scrollPosition.scrollTo(id: id, anchor: .topLeading)
    } else if let row = layout.rows(pageCount: document.pages.count).first(where: {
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

  /// Returns to the page the last jump came from, wherever it is now; deleted pages are skipped.
  private func goBack() {
    if let index = history.goBack(among: document.pages.map(\.id)) { show(index) }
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
  /// The selected tool.
  var tool: DrawingTool = .pen
  /// The style of the strokes drawn by the selected tool.
  var pen: Pen = .standard
  /// The pen tool's style, for a button assigned to the pen while another tool is selected.
  var penToolStyle: Pen = .standard
  /// Whether shape endpoints snap to the grid.
  var snapsToGrid = false
  /// Whether shape directions and the set square snap to 15° steps.
  var snapsAngles = false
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
  /// The selected picture.
  var selectedImage: PageImage.ID?
  /// Called with the picture a press selected, `nil` when it cleared the selection.
  var onSelectImage: (PageImage.ID?) -> Void = { _ in }
  /// Called with a picture and the rectangle a drag moved or resized it to.
  var onChangeImage: (PageImage.ID, CGRect) -> Void = { _, _ in }
  /// Called when the Delete key removes the selected picture.
  var onDeleteImage: (PageImage.ID) -> Void = { _ in }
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
          layers: layers, selection: selection,
          tool: tool, pen: pen, penToolStyle: penToolStyle, snapsToGrid: snapsToGrid,
          snapsAngles: snapsAngles, onPress: onPress, isCurrentPage: isCurrentPage,
          highlights: highlights, textBoxes: textBoxes, textStyle: textStyle,
          onTextCommit: onTextCommit, onTextPreview: onTextPreview,
          onTextEditStart: onTextEditStart, textSelection: textSelection,
          onSelectText: onSelectText, links: links, matches: matches,
          onLink: onLink, onSample: onSample, onStroke: onStroke, onErase: onErase,
          onEraseStart: onEraseStart, onEraseEnd: onEraseEnd, onSelect: onSelect,
          onInsertSpace: onInsertSpace, onTransform: onTransform, onCopy: onCopy,
          onPaste: onPaste, images: images, imageSource: imageSource,
          selectedImage: selectedImage, onSelectImage: onSelectImage,
          onChangeImage: onChangeImage, onDeleteImage: onDeleteImage, onDropImage: onDropImage,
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
