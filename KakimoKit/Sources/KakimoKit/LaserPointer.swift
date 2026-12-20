import CoreGraphics

/// The laser pointer tool: a bright dot that follows the pen and leaves a trail that fades.
///
/// It never touches the page: the trail lives in the view and disappears by itself, so nothing
/// is saved and nothing is undone.
public struct LaserPointer: Hashable, Sendable {
  /// One position of the tip.
  public struct Sample: Hashable, Sendable {
    /// The horizontal position on the page, in points.
    public var x: Double
    /// The vertical position on the page, in points.
    public var y: Double
    /// When the tip was there, in seconds on any clock the caller keeps using.
    public var time: Double

    /// Creates a sample.
    public init(x: Double, y: Double, time: Double) {
      self.x = x
      self.y = y
      self.time = time
    }
  }

  /// The color of the dot and trail, as red, green, blue and alpha components.
  public var color: [Double]
  /// The radius of the dot, in points.
  public var radius: Double
  /// How long the trail takes to fade out, in seconds.
  public var fadeDuration: Double
  /// The positions still visible, oldest first.
  public private(set) var trail: [Sample] = []

  /// Creates a laser pointer: a red dot with a trail of 0.6 seconds.
  public init(
    color: [Double] = [1, 0.1, 0.1, 1], radius: Double = 5, fadeDuration: Double = 0.6
  ) {
    precondition(color.count == 4, "A color has red, green, blue and alpha components")
    self.color = color
    self.radius = max(radius, 0)
    self.fadeDuration = max(fadeDuration, 0.01)
  }

  /// Whether anything is left to draw at `time`.
  public func isVisible(at time: Double) -> Bool {
    guard let last = trail.last else { return false }
    return time - last.time < fadeDuration
  }

  /// Moves the tip, and forgets the positions that have already faded away.
  public mutating func move(to sample: Sample) {
    trail.append(sample)
    forget(before: sample.time)
  }

  /// Drops the positions that are fully faded at `time`.
  public mutating func forget(before time: Double) {
    trail.removeAll { time - $0.time >= fadeDuration }
  }

  /// Draws the trail, fading toward its oldest end, and the dot at its newest position.
  ///
  /// - Parameters:
  ///   - time: The current time, on the clock of the samples.
  ///   - context: The context to draw into, in page orientation.
  public func draw(at time: Double, in context: CGContext) {
    guard let last = trail.last else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.setLineCap(.round)
    context.setLineWidth(radius)
    for (a, b) in zip(trail, trail.dropFirst()) {
      let age = max(time - b.time, 0) / fadeDuration
      guard age < 1 else { continue }
      context.setStrokeColor(
        red: color[0], green: color[1], blue: color[2], alpha: color[3] * (1 - age) * 0.6)
      context.move(to: CGPoint(x: a.x, y: a.y))
      context.addLine(to: CGPoint(x: b.x, y: b.y))
      context.strokePath()
    }
    let fade = max(1 - max(time - last.time, 0) / fadeDuration, 0)
    context.setFillColor(red: color[0], green: color[1], blue: color[2], alpha: color[3] * fade)
    context.fillEllipse(
      in: CGRect(x: last.x - radius, y: last.y - radius, width: 2 * radius, height: 2 * radius))
  }
}
