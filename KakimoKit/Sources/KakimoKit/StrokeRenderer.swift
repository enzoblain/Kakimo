import CoreGraphics

/// Draws strokes with Core Graphics.
///
/// Coordinates are the page's: points with the origin at the top left. The caller provides a
/// context already in that orientation (a flipped `NSView`, or ``makeImage(size:scale:draw:)``).
public enum StrokeRenderer {
  /// The longest piece of a smoothed curve that is drawn as a straight line, in points.
  private static let flatness = 1.5
  /// The most pieces one spline segment is cut into, to bound the cost of a long jump.
  private static let maximumSubdivisions = 12
  /// How much of the previous pressure each pressure sample keeps, which evens out the
  /// stair-steps of a pen's pressure curve.
  private static let pressureInertia = 0.5

  /// A point of the smoothed centerline with its ink radius.
  private struct Sample {
    var x: Double
    var y: Double
    var radius: Double
  }

  /// Draws one stroke with an explicit pen, ignoring the stroke's own.
  ///
  /// The centerline goes through the stroke's points as a Catmull-Rom spline, which rounds the
  /// corners that sampling leaves on fast curves; the width follows pressure. The ink is one
  /// filled outline, so a stroke costs a single fill however long it is, dashes included.
  /// A fill, if the pen has one, is painted first, under the line.
  ///
  /// - Parameters:
  ///   - stroke: The stroke to draw.
  ///   - pen: The pen that gives its style.
  ///   - context: The context to draw into.
  ///   - whiteout: The color a whiteout pen paints: the page's paper, from
  ///     ``PageBackground/whiteoutColor(showsPDF:)``. Defaults to white.
  public static func draw(
    _ stroke: Stroke, pen: Pen, in context: CGContext,
    whiteout: [Double] = PageBackground.whitePaper
  ) {
    let samples = smoothedSamples(of: stroke, pen: pen)
    guard !samples.isEmpty else { return }
    context.saveGState()
    defer { context.restoreGState() }
    // Multiply keeps what is under a highlighter visible, like a marker on printed text.
    if pen.kind == .highlighter { context.setBlendMode(.multiply) }
    let color = pen.renderedColor(whiteout: whiteout)

    if let area = fillArea(of: samples, pen: pen) {
      context.setFillColor(red: color[0], green: color[1], blue: color[2], alpha: pen.fill)
      context.addPath(area)
      context.fillPath(using: .winding)
    }

    context.setFillColor(red: color[0], green: color[1], blue: color[2], alpha: color[3])
    context.addPath(outline(of: samples, pen: pen))
    context.fillPath(using: .winding)
  }

  /// Draws one stroke with its own pen.
  ///
  /// - Parameters:
  ///   - stroke: The stroke to draw.
  ///   - context: The context to draw into.
  ///   - whiteout: The color a whiteout stroke paints. Defaults to white.
  public static func draw(
    _ stroke: Stroke, in context: CGContext, whiteout: [Double] = PageBackground.whitePaper
  ) {
    draw(stroke, pen: stroke.pen, in: context, whiteout: whiteout)
  }

  /// The filled outline of a stroke's line, dashes included, in page coordinates, or `nil`
  /// for an empty stroke.
  ///
  /// It is the shape ``draw(_:pen:in:)`` fills with the ink, so vector exports match the screen.
  static func outlinePath(of stroke: Stroke, pen: Pen) -> CGPath? {
    let samples = smoothedSamples(of: stroke, pen: pen)
    guard !samples.isEmpty else { return nil }
    return outline(of: samples, pen: pen)
  }

  /// The area a stroke's fill covers, in page coordinates, or `nil` when the pen has no fill
  /// or the stroke encloses nothing.
  static func fillAreaPath(of stroke: Stroke, pen: Pen) -> CGPath? {
    fillArea(of: smoothedSamples(of: stroke, pen: pen), pen: pen)
  }

  /// The ink outline of a centerline: whole, or cut into the pen's dashes.
  private static func outline(of samples: [Sample], pen: Pen) -> CGPath {
    guard let pattern = pen.dash.pattern else { return outline(of: samples) }
    let unit = max(pen.width, 1)
    let path = CGMutablePath()
    for run in dashRuns(of: samples, pattern: pattern.map { $0 * unit }) {
      path.addPath(outline(of: run))
    }
    return path
  }

  /// The centerline closed by a straight line from its end to its start, when the pen fills.
  private static func fillArea(of samples: [Sample], pen: Pen) -> CGPath? {
    guard pen.fill > 0, samples.count >= 3 else { return nil }
    let area = CGMutablePath()
    area.addLines(between: samples.map { CGPoint(x: $0.x, y: $0.y) })
    area.closeSubpath()
    return area
  }

  /// Draws strokes with one pen, skipping those that cannot touch a region.
  ///
  /// - Parameters:
  ///   - strokes: The strokes, in drawing order.
  ///   - pen: The pen that gives all their styles.
  ///   - context: The context to draw into.
  ///   - dirtyRect: The region being redrawn, or `nil` to draw everything.
  ///   - whiteout: The color a whiteout pen paints. Defaults to white.
  public static func draw(
    _ strokes: [Stroke], pen: Pen, in context: CGContext, dirtyRect: CGRect? = nil,
    whiteout: [Double] = PageBackground.whitePaper
  ) {
    for stroke in strokes where mayTouch(stroke, pen: pen, dirtyRect: dirtyRect) {
      draw(stroke, pen: pen, in: context, whiteout: whiteout)
    }
  }

  /// Draws strokes, each with its own pen, skipping those that cannot touch a region.
  ///
  /// - Parameters:
  ///   - strokes: The strokes, in drawing order.
  ///   - context: The context to draw into.
  ///   - dirtyRect: The region being redrawn, or `nil` to draw everything.
  ///   - whiteout: The color whiteout strokes paint: the page's paper, from
  ///     ``PageBackground/whiteoutColor(showsPDF:)``. Defaults to white.
  public static func draw(
    _ strokes: [Stroke], in context: CGContext, dirtyRect: CGRect? = nil,
    whiteout: [Double] = PageBackground.whitePaper
  ) {
    for stroke in strokes where mayTouch(stroke, pen: stroke.pen, dirtyRect: dirtyRect) {
      draw(stroke, pen: stroke.pen, in: context, whiteout: whiteout)
    }
  }

  private static func mayTouch(_ stroke: Stroke, pen: Pen, dirtyRect: CGRect?) -> Bool {
    guard let dirtyRect, let bounds = stroke.bounds else { return true }
    let reach = pen.width / 2
    let box = CGRect(
      x: bounds.minX - reach, y: bounds.minY - reach,
      width: bounds.width + 2 * reach, height: bounds.height + 2 * reach)
    return box.intersects(dirtyRect)
  }

  /// Draws strokes on a white page into a bitmap, for tests and export.
  ///
  /// - Parameters:
  ///   - size: The page size, in points.
  ///   - scale: Pixels per point.
  ///   - draw: Called with a context in page orientation (origin top left).
  ///   - clearsToWhite: Whether to fill the bitmap white first; `false` leaves it transparent.
  /// - Returns: The image, or `nil` if the bitmap cannot be created.
  public static func makeImage(
    size: PageSize, scale: Double = 1, draw: (CGContext) -> Void, clearsToWhite: Bool = true
  ) -> CGImage? {
    let width = Int((size.width * scale).rounded(.up))
    let height = Int((size.height * scale).rounded(.up))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    if clearsToWhite {
      context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
    // Flip to the page's top-left origin.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    draw(context)
    return context.makeImage()
  }

  // MARK: Geometry

  /// Smooths the stroke's points into a denser centerline with a radius at each sample.
  private static func smoothedSamples(of stroke: Stroke, pen: Pen) -> [Sample] {
    let points = stroke.points
    guard !points.isEmpty else { return [] }

    var radii: [Double] = []
    radii.reserveCapacity(points.count)
    var pressure = points[0].pressure
    for point in points {
      pressure = pressureInertia * pressure + (1 - pressureInertia) * point.pressure
      radii.append(pen.radius(atPressure: pressure))
    }

    var samples = [Sample(x: points[0].x, y: points[0].y, radius: radii[0])]
    guard points.count > 1 else { return samples }

    for i in 0..<(points.count - 1) {
      // Missing neighbors at the ends repeat the end point, which flattens the curve there.
      let p0 = points[max(i - 1, 0)]
      let p1 = points[i]
      let p2 = points[i + 1]
      let p3 = points[min(i + 2, points.count - 1)]
      let length = ((p2.x - p1.x) * (p2.x - p1.x) + (p2.y - p1.y) * (p2.y - p1.y)).squareRoot()
      let steps = min(max(Int((length / flatness).rounded(.up)), 1), maximumSubdivisions)
      for step in 1...steps {
        let t = Double(step) / Double(steps)
        samples.append(
          Sample(
            x: stroke.isPolyline ? p1.x + (p2.x - p1.x) * t : catmullRom(p0.x, p1.x, p2.x, p3.x, t),
            y: stroke.isPolyline ? p1.y + (p2.y - p1.y) * t : catmullRom(p0.y, p1.y, p2.y, p3.y, t),
            radius: radii[i] + (radii[i + 1] - radii[i]) * t))
      }
    }
    return samples
  }

  /// Cuts the centerline into the "drawn" parts of a dash pattern.
  ///
  /// - Parameters:
  ///   - samples: The smoothed centerline.
  ///   - pattern: Alternating drawn and skipped lengths in points, starting with a drawn one.
  /// - Returns: One run of samples per drawn part. A drawn length of 0 gives a run of a single
  ///   sample, which the outline turns into a round dot.
  private static func dashRuns(of samples: [Sample], pattern: [Double]) -> [[Sample]] {
    guard pattern.reduce(0, +) > 0 else { return [samples] }
    var runs: [[Sample]] = []
    var current = [samples[0]]
    var index = 0
    var remaining = pattern[0]
    var drawing = true
    for i in 0..<(samples.count - 1) {
      let a = samples[i]
      let b = samples[i + 1]
      let length = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
      guard length > 0 else { continue }
      var position = 0.0
      while length - position > remaining {
        position += remaining
        let t = position / length
        let split = Sample(
          x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t,
          radius: a.radius + (b.radius - a.radius) * t)
        if drawing {
          current.append(split)
          runs.append(current)
          current = []
        } else {
          current = [split]
        }
        drawing.toggle()
        index = (index + 1) % pattern.count
        remaining = pattern[index]
      }
      remaining -= length - position
      if drawing { current.append(b) }
    }
    if drawing && !current.isEmpty { runs.append(current) }
    return runs
  }

  private static func catmullRom(
    _ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, _ t: Double
  ) -> Double {
    let t2 = t * t
    let t3 = t2 * t
    return 0.5
      * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
        + (3 * p1 - p0 - 3 * p2 + p3) * t3)
  }

  /// The filled shape of a variable-width line: both sides offset by the radius, plus a round
  /// cap at each end (a lone sample becomes a dot).
  private static func outline(of samples: [Sample]) -> CGPath {
    let path = CGMutablePath()
    func cap(_ sample: Sample) {
      path.addEllipse(
        in: CGRect(
          x: sample.x - sample.radius, y: sample.y - sample.radius,
          width: 2 * sample.radius, height: 2 * sample.radius))
    }
    cap(samples[0])
    guard samples.count > 1 else { return path }
    cap(samples[samples.count - 1])

    var left: [CGPoint] = []
    var right: [CGPoint] = []
    left.reserveCapacity(samples.count)
    right.reserveCapacity(samples.count)
    var tangent = (x: 1.0, y: 0.0)
    for i in samples.indices {
      let before = samples[max(i - 1, 0)]
      let after = samples[min(i + 1, samples.count - 1)]
      let dx = after.x - before.x
      let dy = after.y - before.y
      let length = (dx * dx + dy * dy).squareRoot()
      // Coincident neighbors keep the previous direction instead of a zero normal.
      if length > 1e-9 { tangent = (dx / length, dy / length) }
      let s = samples[i]
      left.append(CGPoint(x: s.x - tangent.y * s.radius, y: s.y + tangent.x * s.radius))
      right.append(CGPoint(x: s.x + tangent.y * s.radius, y: s.y - tangent.x * s.radius))
    }
    var ring = left + right.reversed()
    // The caps wind counter-clockwise; a ring that winds the other way would cancel them where
    // they overlap and leave a hole at each end of a straight line.
    var area = 0.0
    for i in ring.indices {
      let next = ring[(i + 1) % ring.count]
      area += ring[i].x * next.y - next.x * ring[i].y
    }
    if area < 0 { ring.reverse() }
    path.addLines(between: ring)
    path.closeSubpath()
    return path
  }
}
