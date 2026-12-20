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

  /// Draws one stroke.
  ///
  /// The centerline goes through the stroke's points as a Catmull-Rom spline, which rounds the
  /// corners that sampling leaves on fast curves; the width follows pressure. The ink is one
  /// filled outline, so a stroke costs a single fill however long it is.
  ///
  /// - Parameters:
  ///   - stroke: The stroke to draw.
  ///   - pen: The pen that gives its color and width.
  ///   - context: The context to draw into.
  public static func draw(_ stroke: Stroke, pen: Pen, in context: CGContext) {
    guard let path = outlinePath(of: stroke, pen: pen) else { return }
    context.setFillColor(
      red: pen.color[0], green: pen.color[1], blue: pen.color[2], alpha: pen.color[3])
    context.addPath(path)
    context.fillPath(using: .winding)
  }

  /// The filled outline of a stroke, in page coordinates, or `nil` for an empty stroke.
  ///
  /// It is the shape ``draw(_:pen:in:)`` fills, so vector exports match the screen.
  static func outlinePath(of stroke: Stroke, pen: Pen) -> CGPath? {
    let samples = smoothedSamples(of: stroke, pen: pen)
    guard !samples.isEmpty else { return nil }
    return outline(of: samples)
  }

  /// Draws strokes, skipping those that cannot touch a region.
  ///
  /// - Parameters:
  ///   - strokes: The strokes, in drawing order.
  ///   - pen: The pen that gives their color and width.
  ///   - context: The context to draw into.
  ///   - dirtyRect: The region being redrawn, or `nil` to draw everything.
  public static func draw(
    _ strokes: [Stroke], pen: Pen, in context: CGContext, dirtyRect: CGRect? = nil
  ) {
    for stroke in strokes {
      if let dirtyRect, let bounds = stroke.bounds {
        let reach = pen.width / 2
        let box = CGRect(
          x: bounds.minX - reach, y: bounds.minY - reach,
          width: bounds.width + 2 * reach, height: bounds.height + 2 * reach)
        guard box.intersects(dirtyRect) else { continue }
      }
      draw(stroke, pen: pen, in: context)
    }
  }

  /// Draws strokes on a white page into a bitmap, for tests and export.
  ///
  /// - Parameters:
  ///   - size: The page size, in points.
  ///   - scale: Pixels per point.
  ///   - draw: Called with a context in page orientation (origin top left).
  /// - Returns: The image, or `nil` if the bitmap cannot be created.
  public static func makeImage(
    size: PageSize, scale: Double = 1, draw: (CGContext) -> Void
  ) -> CGImage? {
    let width = Int((size.width * scale).rounded(.up))
    let height = Int((size.height * scale).rounded(.up))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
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
            x: catmullRom(p0.x, p1.x, p2.x, p3.x, t),
            y: catmullRom(p0.y, p1.y, p2.y, p3.y, t),
            radius: radii[i] + (radii[i + 1] - radii[i]) * t))
      }
    }
    return samples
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
    path.addLines(between: left + right.reversed())
    path.closeSubpath()
    return path
  }
}
