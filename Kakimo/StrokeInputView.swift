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
  /// Called for every sample of the stroke being drawn.
  var onSample: (InputSample) -> Void
  /// Called with each finished stroke.
  var onStroke: (Stroke) -> Void

  func makeNSView(context: Context) -> StrokeInputView {
    let view = StrokeInputView()
    view.pageSize = pageSize
    view.strokes = strokes
    view.onSample = onSample
    view.onStroke = onStroke
    return view
  }

  func updateNSView(_ view: StrokeInputView, context: Context) {
    view.pageSize = pageSize
    view.strokes = strokes
    view.onSample = onSample
    view.onStroke = onStroke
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

  /// The pen that draws every stroke; the tool settings arrive with the toolbar.
  private let pen = Pen()
  /// The stroke being drawn, `nil` between strokes.
  private var stroke: Stroke?
  /// The timestamp of the stroke's first event, which point times are measured from.
  private var strokeStart: TimeInterval = 0
  /// The pen end near the tablet, set by proximity events; `nil` when no pen is near.
  private var tabletDevice: InputDevice?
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
    stroke = Stroke()
    strokeStart = event.timestamp
    trackpadPressure = nil
    add(event)
  }

  override func mouseDragged(with event: NSEvent) {
    add(event)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    StrokeRenderer.draw(strokes, pen: pen, in: context, dirtyRect: dirtyRect)
    if let stroke {
      StrokeRenderer.draw([stroke], pen: pen, in: context, dirtyRect: dirtyRect)
    }
  }

  override func mouseUp(with event: NSEvent) {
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

  override func tabletProximity(with event: NSEvent) {
    guard event.isEnteringProximity else {
      tabletDevice = nil
      return
    }
    tabletDevice = event.pointingDeviceType == .eraser ? .eraser : .pen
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
