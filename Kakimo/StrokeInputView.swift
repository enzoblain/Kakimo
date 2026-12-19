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
  /// Draws wide translucent strokes that leave the ink underneath visible.
  case highlighter
  /// Draws opaque white strokes that hide the ink underneath.
  case whiteout
  /// Shows a fading trail under the tip without drawing anything on the page.
  case laser
  /// Draws a geometric shape between the press point and the release point.
  case shape(ShapeKind)
  /// Draws a smooth curve through the points clicked one by one; a double click ends it.
  case spline
  /// Draws like the pen, then replaces the stroke with the line, rectangle or ellipse it
  /// resembles when the pen lifts, if any.
  case recognizer

  /// The eraser mode of this tool, or `nil` if it is not an eraser.
  var eraserMode: Eraser.Mode? {
    switch self {
    case .pen, .highlighter, .whiteout, .laser, .shape, .spline, .recognizer: nil
    case .partialEraser: .partial
    case .strokeEraser: .stroke
    }
  }
}

extension DrawingTool {
  /// Whether the tool leaves strokes on the page.
  var drawsStrokes: Bool {
    switch self {
    case .pen, .highlighter, .whiteout, .shape, .spline, .recognizer: true
    case .partialEraser, .strokeEraser, .laser: false
    }
  }

  /// The tool whose style this tool uses: every shape tool and the recognizer draw with the
  /// pen's style, so a color picked for one carries over to the others.
  var styleTool: DrawingTool {
    switch self {
    case .shape, .spline, .recognizer: .pen
    default: self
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
  /// The finished strokes of the page, drawn under the one in progress.
  var strokes: [Stroke] = []
  /// The selected tool. The eraser end of a tablet pen erases whatever tool is selected.
  var tool: DrawingTool = .pen
  /// The style of the strokes drawn by the selected tool.
  var pen: Pen = .standard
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
    view.strokes = strokes
    view.tool = tool
    view.pen = pen
    view.onSample = onSample
    view.onStroke = onStroke
    view.onErase = onErase
    view.onEraseStart = onEraseStart
    view.onEraseEnd = onEraseEnd
    return view
  }

  func updateNSView(_ view: StrokeInputView, context: Context) {
    view.pageSize = pageSize
    view.strokes = strokes
    view.tool = tool
    view.pen = pen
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
  /// The page size, in points. Setting it keeps the bounds on the page, so a zoomed frame
  /// scales the drawing instead of changing the coordinates of input.
  var pageSize: CGSize = .zero {
    didSet { fitBoundsToPage() }
  }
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
  var tool: DrawingTool = .pen {
    didSet {
      // Control points of an unfinished spline make no sense for another tool.
      if tool != oldValue, !splineControls.isEmpty {
        splineControls = []
        stroke = nil
        needsDisplay = true
      }
    }
  }
  /// The style given to each new stroke.
  var pen: Pen = .standard

  /// Where the drag of a shape tool started, `nil` outside a shape gesture.
  private var shapeAnchor: StrokePoint?
  /// The control points of the spline being placed.
  private var splineControls: [StrokePoint] = []

  /// The laser pointer's trail, which is never saved.
  private var laser = LaserPointer()
  /// Redraws the fading trail until it is gone.
  private var laserTimer: Timer?

  /// The eraser tip radius, in points; the size setting arrives with the toolbar.
  private let eraserRadius = 6.0
  /// The eraser mode of the gesture in progress, `nil` while drawing or between gestures.
  private var erasing: Eraser.Mode?
  /// Where the eraser tip was at the previous event of the gesture.
  private var eraserPosition: (x: Double, y: Double) = (0, 0)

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
    // The mode is fixed for the whole gesture, so lifting the pen mid-way cannot switch it.
    // A pen flipped to its eraser end uses the selected eraser, or the partial one.
    erasing = tabletDevice == .eraser ? (tool.eraserMode ?? .partial) : tool.eraserMode
    if let mode = erasing {
      onEraseStart()
      let location = convert(event.locationInWindow, from: nil)
      eraserPosition = (location.x, location.y)
      erase(mode: mode, to: eraserPosition)
      return
    }
    if tool == .laser {
      pointLaser(at: convert(event.locationInWindow, from: nil))
      return
    }
    if case .shape = tool {
      strokeStart = event.timestamp
      shapeAnchor = shapePoint(event)
      return
    }
    if tool == .spline {
      if splineControls.isEmpty { strokeStart = event.timestamp }
      splineControls.append(shapePoint(event))
      if event.clickCount >= 2 {
        finishSpline()
      } else {
        stroke = ShapeBuilder.spline(through: splineControls, pen: pen)
        needsDisplay = true
      }
      return
    }
    stroke = Stroke(pen: pen)
    strokeStart = event.timestamp
    trackpadPressure = nil
    add(event)
  }

  /// The event's position and time as a point with full pressure, for shape tools.
  private func shapePoint(_ event: NSEvent) -> StrokePoint {
    let location = convert(event.locationInWindow, from: nil)
    return StrokePoint(x: location.x, y: location.y, time: event.timestamp - strokeStart)
  }

  /// Commits the spline being placed, if it has two distinct points.
  private func finishSpline() {
    if let finished = ShapeBuilder.spline(through: splineControls, pen: pen) {
      commit(finished)
    }
    splineControls = []
    stroke = nil
    needsDisplay = true
  }

  /// Adds a finished stroke to the page; until the owner's update lands it stays drawn here
  /// so the ink never blinks.
  private func commit(_ finished: Stroke) {
    strokes.append(finished)
    onStroke(finished)
  }

  override func mouseDragged(with event: NSEvent) {
    if let mode = erasing {
      onEraseStart()
      let location = convert(event.locationInWindow, from: nil)
      erase(mode: mode, to: (location.x, location.y))
      return
    }
    if tool == .laser {
      pointLaser(at: convert(event.locationInWindow, from: nil))
      return
    }
    if let anchor = shapeAnchor, case .shape(let kind) = tool {
      stroke = ShapeBuilder.stroke(kind, from: anchor, to: shapePoint(event), pen: pen)
      needsDisplay = true
      return
    }
    if tool == .spline { return }
    add(event)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    StrokeRenderer.draw(strokes, in: context, dirtyRect: dirtyRect)
    if let stroke {
      StrokeRenderer.draw([stroke], in: context, dirtyRect: dirtyRect)
    }
    laser.draw(at: ProcessInfo.processInfo.systemUptime, in: context)
  }

  override func mouseUp(with event: NSEvent) {
    if erasing != nil {
      erasing = nil
      onEraseEnd()
      return
    }
    if tool == .laser { return }
    if tool == .spline { return }
    if shapeAnchor != nil {
      shapeAnchor = nil
      if let finished = stroke { commit(finished) }
      stroke = nil
      needsDisplay = true
      return
    }
    // The release event is not added: a pen reports zero pressure as it lifts, which would
    // end every stroke on a hairline.
    if var finished = stroke, !finished.isEmpty {
      if tool == .recognizer, let clean = ShapeRecognizer.recognize(finished) {
        finished = clean.stroke
      }
      commit(finished)
    }
    stroke = nil
    needsDisplay = true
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

  /// Moves the laser dot and starts the timer that fades its trail.
  private func pointLaser(at location: CGPoint) {
    let now = ProcessInfo.processInfo.systemUptime
    let before = laserBounds()
    laser.move(to: .init(x: location.x, y: location.y, time: now))
    setNeedsDisplay(before.union(laserBounds()))
    guard laserTimer == nil else { return }
    laserTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) {
      [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        let area = self.laserBounds()
        self.laser.forget(before: ProcessInfo.processInfo.systemUptime)
        self.setNeedsDisplay(area)
        if self.laser.trail.isEmpty {
          self.laserTimer?.invalidate()
          self.laserTimer = nil
        }
      }
    }
  }

  /// The region the laser's trail and dot cover.
  private func laserBounds() -> CGRect {
    guard let first = laser.trail.first else { return .zero }
    var box = CGRect(x: first.x, y: first.y, width: 0, height: 0)
    for sample in laser.trail {
      box = box.union(CGRect(x: sample.x, y: sample.y, width: 0, height: 0))
    }
    return box.insetBy(dx: -laser.radius - 2, dy: -laser.radius - 2)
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
    let reach = (stroke?.pen.width ?? 0) + 2
    setNeedsDisplay(box.insetBy(dx: -reach, dy: -reach))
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
