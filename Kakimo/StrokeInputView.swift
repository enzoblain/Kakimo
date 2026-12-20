import AppKit
import KakimoKit
import SwiftUI

/// The kind of device a stroke is being drawn with, as far as AppKit can tell.
enum InputDevice: Equatable {
  /// A mouse or a trackpad: AppKit does not tell them apart in mouse events.
  case pointer
  /// The tip of a tablet pen.
  case pen
  /// The eraser end of a tablet pen.
  case eraser
}

/// The tool the pointer or the pen's tip acts with.
enum DrawingTool: Hashable {
  /// Draws strokes.
  case pen
  /// Erases only the part of a stroke under the tip.
  case partialEraser
  /// Erases every stroke the tip touches.
  case strokeEraser
  /// Selects the text of a PDF page, to copy or highlight.
  case selectText
  /// Draws nothing: a click follows the link under it.
  case hand

  /// The eraser mode of this tool, or `nil` for the pen.
  var eraserMode: Eraser.Mode? {
    switch self {
    case .pen, .selectText, .hand: nil
    case .partialEraser: .partial
    case .strokeEraser: .stroke
    }
  }
}

/// One input sample as it reaches the drawing view, for the debug overlay.
struct InputSample: Equatable {
  /// The device that produced the sample.
  var device: InputDevice
  /// The sample, in page coordinates.
  var point: StrokePoint
  /// The number of points in the stroke being drawn.
  var pointCount: Int
}

/// The page's input layer: turns mouse, trackpad and tablet events into strokes.
///
/// Its coordinates are the page's own, in points with the origin at the top left, and they
/// stay so at any zoom: the view's frame grows with the zoom while its bounds stay the page,
/// so AppKit redraws the ink at the screen's resolution and converts event positions itself.
struct StrokeInput: NSViewRepresentable {
  /// The page size, in points: the view's bounds, whatever its zoomed frame.
  var pageSize: CGSize
  /// The paper drawn under the strokes.
  var background: PageBackground = .plain
  /// The PDF page drawn as the paper in place of the pattern.
  var pdfPage: CGPDFPage?
  /// The finished strokes of the page, drawn under the one in progress.
  var strokes: [Stroke] = []
  /// The strokes of the visible layers below the active one, drawn under `strokes`.
  var strokesBelow: [Stroke] = []
  /// The strokes of the visible layers above the active one, drawn over `strokes`.
  var strokesAbove: [Stroke] = []
  /// The highlights over the page's text, drawn under the strokes.
  var highlights: [Highlight] = []
  /// The areas of the selected text, drawn over the paper.
  var selection: [CGRect] = []
  /// The selected tool. The eraser end of a tablet pen erases whatever tool is selected.
  var tool: DrawingTool = .pen
  /// Called as a text selection drag moves, with where it began and where it is; `nil` ends a
  /// selection that a plain click cleared.
  var onSelectText: ((CGPoint, CGPoint)?) -> Void = { _ in }
  /// The PDF page's links, followed by a click with the hand tool or a ⌘-click.
  var links: [PDFLink] = []
  /// The areas of the search results to highlight, in page coordinates.
  var matches: [CGRect] = []
  /// Called with the target of a link that was clicked.
  var onLink: (PDFLinkTarget) -> Void = { _ in }
  /// Called for every sample of the stroke being drawn.
  var onSample: (InputSample) -> Void
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }
  /// Called when an eraser gesture starts.
  var onEraseStart: () -> Void = {}
  /// Called when an eraser gesture ends.
  var onEraseEnd: () -> Void = {}

  func makeNSView(context: Context) -> StrokeInputView {
    let view = StrokeInputView()
    view.pageSize = pageSize
    view.background = background
    view.pdfPage = pdfPage
    view.links = links
    view.matches = matches
    view.onLink = onLink
    view.strokes = strokes
    view.strokesBelow = strokesBelow
    view.strokesAbove = strokesAbove
    view.highlights = highlights
    view.selection = selection
    view.tool = tool
    view.onSelectText = onSelectText
    view.onSample = onSample
    view.onStroke = onStroke
    view.onErase = onErase
    view.onEraseStart = onEraseStart
    view.onEraseEnd = onEraseEnd
    return view
  }

  func updateNSView(_ view: StrokeInputView, context: Context) {
    view.pageSize = pageSize
    view.background = background
    view.pdfPage = pdfPage
    view.links = links
    view.matches = matches
    view.onLink = onLink
    view.strokes = strokes
    view.strokesBelow = strokesBelow
    view.strokesAbove = strokesAbove
    view.highlights = highlights
    view.selection = selection
    view.tool = tool
    view.onSelectText = onSelectText
    view.onSample = onSample
    view.onStroke = onStroke
    view.onErase = onErase
    view.onEraseStart = onEraseStart
    view.onEraseEnd = onEraseEnd
  }
}

/// The AppKit view behind ``StrokeInput``.
///
/// AppKit, not SwiftUI, because only `NSEvent` carries tablet pressure, tilt, proximity and
/// the precise timestamps of each sample.
final class StrokeInputView: NSView {
  /// The finished strokes of the page. Replacing them redraws the whole view.
  var strokes: [Stroke] = [] {
    didSet {
      if strokes != oldValue { needsDisplay = true }
    }
  }
  /// The strokes of the visible layers below the active one; they cannot be erased.
  var strokesBelow: [Stroke] = [] {
    didSet {
      if strokesBelow != oldValue { needsDisplay = true }
    }
  }
  /// The strokes of the visible layers above the active one; they cannot be erased.
  var strokesAbove: [Stroke] = [] {
    didSet {
      if strokesAbove != oldValue { needsDisplay = true }
    }
  }
  /// The page size, in points. Setting it keeps the bounds on the page, so a zoomed frame
  /// scales the drawing instead of changing the coordinates of input.
  var pageSize: CGSize = .zero {
    didSet { fitBoundsToPage() }
  }
  /// The paper drawn under the strokes.
  var background: PageBackground = .plain {
    didSet {
      if background != oldValue { needsDisplay = true }
    }
  }
  /// The highlights over the page's text.
  var highlights: [Highlight] = [] {
    didSet {
      if highlights != oldValue { needsDisplay = true }
    }
  }
  /// The areas of the selected text.
  var selection: [CGRect] = [] {
    didSet {
      if selection != oldValue { needsDisplay = true }
    }
  }
  /// Called as a text selection drag moves; `nil` when a click cleared the selection.
  var onSelectText: ((CGPoint, CGPoint)?) -> Void = { _ in }
  /// Where the text selection drag in progress began.
  private var selectionStart: CGPoint?
  /// The PDF page drawn as the paper in place of the pattern.
  var pdfPage: CGPDFPage? {
    didSet {
      if pdfPage !== oldValue { needsDisplay = true }
    }
  }
  /// The PDF page's links, followed by a click with the hand tool or a ⌘-click.
  var links: [PDFLink] = []
  /// The areas of the search results to highlight, in page coordinates.
  var matches: [CGRect] = [] {
    didSet {
      if matches != oldValue { needsDisplay = true }
    }
  }
  /// Called with the target of a link that was clicked.
  var onLink: (PDFLinkTarget) -> Void = { _ in }
  /// Called for every sample of the stroke being drawn.
  var onSample: (InputSample) -> Void = { _ in }
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void = { _ in }
  /// Called with the page's strokes after each erasure that changed them.
  var onErase: ([Stroke]) -> Void = { _ in }
  /// Called when an eraser gesture starts.
  var onEraseStart: () -> Void = {}
  /// Called when an eraser gesture ends.
  var onEraseEnd: () -> Void = {}
  /// The selected tool.
  var tool: DrawingTool = .pen

  /// The eraser tip radius, in points; the size setting arrives with the toolbar.
  private let eraserRadius = 6.0
  /// The eraser mode of the gesture in progress, `nil` while drawing or between gestures.
  private var erasing: Eraser.Mode?
  /// Where the eraser tip was at the previous event of the gesture.
  private var eraserPosition: (x: Double, y: Double) = (0, 0)

  /// The pen that draws every stroke; the tool settings arrive with the toolbar.
  private let pen = Pen()
  /// The stroke being drawn, `nil` between strokes.
  private var stroke: Stroke?
  /// The timestamp of the stroke's first event, which point times are measured from.
  private var strokeStart: TimeInterval = 0
  /// The pen end near the tablet, set by proximity events; `nil` when no pen is near.
  private var tabletDevice: InputDevice?
  /// Monitors that feed `tabletDevice`; see ``viewDidMoveToWindow()``.
  private var localProximityMonitor: Any?
  private var globalProximityMonitor: Any?
  /// The latest Force Touch pressure of the trackpad during the current stroke.
  private var trackpadPressure: Double?

  override init(frame: NSRect) {
    super.init(frame: frame)
    // Generic pressure gives a continuous force reading instead of a force click at the
    // second stage, which would interrupt the stroke.
    pressureConfiguration = NSPressureConfiguration(pressureBehavior: .primaryGeneric)
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("StrokeInputView is created in code only")
  }

  // AppKit rescales the bounds along with the frame; put them back on the page.
  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    fitBoundsToPage()
  }

  private func fitBoundsToPage() {
    guard pageSize != .zero, bounds != NSRect(origin: .zero, size: pageSize) else { return }
    bounds = NSRect(origin: .zero, size: pageSize)
    needsDisplay = true
  }

  override var isFlipped: Bool { true }

  // Strokes start on the first click, even when the window is in the background, as a pen
  // touching an inactive window is meant to write, not to activate it first.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    let location = convert(event.locationInWindow, from: nil)
    if tool == .hand || event.modifierFlags.contains(.command) {
      if let link = links.last(where: { $0.rect.contains(location) }) { onLink(link.target) }
      if tool == .hand { return }
      // A ⌘-click that missed every link draws like any other click.
      if links.contains(where: { $0.rect.contains(location) }) { return }
    }
    // The mode is fixed for the whole gesture, so lifting the pen mid-way cannot switch it.
    // A pen flipped to its eraser end uses the selected eraser, or the partial one.
    if tool == .selectText {
      selectionStart = convert(event.locationInWindow, from: nil)
      onSelectText(nil)
      return
    }
    erasing = tabletDevice == .eraser ? (tool.eraserMode ?? .partial) : tool.eraserMode
    if let mode = erasing {
      onEraseStart()
      eraserPosition = (location.x, location.y)
      erase(mode: mode, to: eraserPosition)
      return
    }
    stroke = Stroke()
    strokeStart = event.timestamp
    trackpadPressure = nil
    add(event)
  }

  override func mouseDragged(with event: NSEvent) {
    if let start = selectionStart {
      onSelectText((start, convert(event.locationInWindow, from: nil)))
      return
    }
    if let mode = erasing {
      onEraseStart()
      let location = convert(event.locationInWindow, from: nil)
      erase(mode: mode, to: (location.x, location.y))
      return
    }
    add(event)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    // The frame grows with the zoom while the bounds stay the page, so their ratio is the zoom.
    let zoom = pageSize.width > 0 ? frame.width / pageSize.width : 1
    let size = PageSize(width: pageSize.width, height: pageSize.height)
    if let pdfPage {
      // The PDF brings its own ruling; only the paper color shows through its transparency.
      BackgroundRenderer.draw(.plain, size: size, in: context, zoom: zoom, dirtyRect: dirtyRect)
      PDFBackground.draw(pdfPage, size: size, in: context, dirtyRect: dirtyRect)
    } else {
      BackgroundRenderer.draw(background, size: size, in: context, zoom: zoom, dirtyRect: dirtyRect)
    }
    HighlightRenderer.draw(highlights, in: context)
    if !selection.isEmpty {
      context.setFillColor(NSColor.selectedTextBackgroundColor.withAlphaComponent(0.4).cgColor)
      context.fill(selection)
    }
    StrokeRenderer.draw(strokesBelow, pen: pen, in: context, dirtyRect: dirtyRect)
    StrokeRenderer.draw(strokes, pen: pen, in: context, dirtyRect: dirtyRect)
    StrokeRenderer.draw(strokesAbove, pen: pen, in: context, dirtyRect: dirtyRect)
    if !matches.isEmpty {
      context.setFillColor(NSColor.systemYellow.withAlphaComponent(0.4).cgColor)
      for rect in matches where rect.intersects(dirtyRect) { context.fill(rect) }
    }
    if let stroke {
      StrokeRenderer.draw([stroke], pen: pen, in: context, dirtyRect: dirtyRect)
    }
  }

  override func mouseUp(with event: NSEvent) {
    if selectionStart != nil {
      selectionStart = nil
      return
    }
    if erasing != nil {
      erasing = nil
      onEraseEnd()
      return
    }
    // The release event is not added: a pen reports zero pressure as it lifts, which would
    // end every stroke on a hairline.
    if let finished = stroke, !finished.isEmpty {
      // The finished stroke joins `strokes` through the owner; until that update lands it
      // stays drawn here so the ink never blinks.
      strokes.append(finished)
      onStroke(finished)
    }
    stroke = nil
  }

  override func pressureChange(with event: NSEvent) {
    guard stroke != nil, !isTabletEvent(event) else { return }
    trackpadPressure = Double(event.pressure)
  }

  /// Follows the pen's end through event monitors, not through `tabletProximity(with:)`.
  ///
  /// AppKit sends proximity events along the responder chain like mouse-moved events, and
  /// this view sits inside a SwiftUI hosting view without being first responder, so it would
  /// miss them. The local monitor sees them whichever view is first responder; the global one
  /// sees those that arrive while another app is active, so a pen flipped before the first
  /// click into this window is still known.
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    removeProximityMonitors()
    guard window != nil else { return }
    localProximityMonitor = NSEvent.addLocalMonitorForEvents(matching: .tabletProximity) {
      [weak self] event in
      self?.track(event)
      return event
    }
    globalProximityMonitor = NSEvent.addGlobalMonitorForEvents(matching: .tabletProximity) {
      [weak self] event in
      self?.track(event)
    }
  }

  deinit {
    removeProximityMonitors()
  }

  private func removeProximityMonitors() {
    for monitor in [localProximityMonitor, globalProximityMonitor] {
      if let monitor { NSEvent.removeMonitor(monitor) }
    }
    localProximityMonitor = nil
    globalProximityMonitor = nil
    tabletDevice = nil
  }

  /// Records which end of the pen is near the tablet, or none once it leaves.
  private func track(_ event: NSEvent) {
    guard event.isEnteringProximity else {
      tabletDevice = nil
      return
    }
    tabletDevice = event.pointingDeviceType == .eraser ? .eraser : .pen
  }

  /// Moves the eraser tip to a new position, erasing what it sweeps over.
  private func erase(mode: Eraser.Mode, to position: (x: Double, y: Double)) {
    let eraser = Eraser(mode: mode, radius: eraserRadius)
    let remaining = eraser.erase(strokes, from: eraserPosition, to: position)
    eraserPosition = position
    if remaining != strokes {
      strokes = remaining
      onErase(remaining)
    }
  }

  /// Adds the event's position, pressure, tilt and time to the stroke being drawn.
  private func add(_ event: NSEvent) {
    guard stroke != nil else { return }
    let location = convert(event.locationInWindow, from: nil)
    let isTablet = isTabletEvent(event)
    let pressure: Double
    if isTablet {
      pressure = Double(event.pressure)
    } else {
      // A mouse reports 1 while its button is down; a Force Touch trackpad reports its force
      // through pressure events, not on the drag events themselves.
      pressure = trackpadPressure ?? 1
    }
    let point = StrokePoint(
      x: location.x,
      y: location.y,
      pressure: pressure,
      tiltX: isTablet ? event.tilt.x : 0,
      tiltY: isTablet ? event.tilt.y : 0,
      time: event.timestamp - strokeStart
    )
    stroke?.append(point)
    invalidateTail()
    onSample(
      InputSample(
        device: isTablet ? (tabletDevice ?? .pen) : .pointer,
        point: point,
        pointCount: stroke?.points.count ?? 0
      )
    )
  }

  /// Redraws the part of the page the latest point changed.
  ///
  /// A spline segment depends on its neighbors, so the last few points can move when a new one
  /// arrives; the region covers them and the pen's width. A lone point has no tail to cover.
  private func invalidateTail() {
    guard let points = stroke?.points else { return }
    let tail = points.suffix(4)
    guard let first = tail.first else { return }
    var box = CGRect(x: first.x, y: first.y, width: 0, height: 0)
    for point in tail {
      box = box.union(CGRect(x: point.x, y: point.y, width: 0, height: 0))
    }
    setNeedsDisplay(box.insetBy(dx: -pen.width - 2, dy: -pen.width - 2))
  }

  /// Whether the event comes from a tablet pen rather than a mouse or a trackpad.
  private func isTabletEvent(_ event: NSEvent) -> Bool {
    switch event.type {
    case .tabletPoint:
      return true
    case .leftMouseDown, .leftMouseDragged, .leftMouseUp:
      return event.subtype == .tabletPoint
    default:
      return false
    }
  }
}
