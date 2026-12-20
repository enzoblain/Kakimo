import Foundation

/// The preset sizes of the drawing tools, in points: the five steps of Xournal++'s menus.
public enum ToolSizes {
  /// The pen's very fine, fine, medium, thick and very thick widths.
  public static let pen: [Double] = [0.42, 0.85, 1.41, 2.26, 5.67]
  /// The highlighter's widths, from very fine to very thick.
  public static let highlighter: [Double] = [1, 2.83, 8.5, 19.84, 30]
  /// The erasers' diameters, from very fine to very thick.
  public static let eraser: [Double] = [1, 2.83, 8.5, 12, 18]

  /// The eraser diameter a new window starts with: the medium-thick step.
  public static let defaultEraser = 12.0

  /// The names of the five steps, thinnest first.
  public static let titles = ["Very Fine", "Fine", "Medium", "Thick", "Very Thick"]
}

/// How the pen's drawing is processed before it becomes a stroke: pressure, stabilizing, the
/// filter for accidental taps, the cursor and the default tool.
public struct DrawingSettings: Codable, Equatable, Sendable {
  /// How the points of a stroke are averaged to steady a shaky hand.
  public enum Smoothing: String, CaseIterable, Codable, Sendable {
    /// Points are kept as the device reports them.
    case none
    /// Each point becomes the mean of the latest ones.
    case average
    /// Like ``average``, but the newest points weigh more, so the line lags less.
    case gaussian
  }

  /// What the pointer looks like over the page while a drawing tool is selected.
  public enum CursorStyle: String, CaseIterable, Codable, Sendable {
    /// A dot in the pen's color, or a circle of the eraser's size.
    case dot
    /// The system arrow.
    case arrow
    /// No cursor.
    case hidden
  }

  /// The tool the Default Tool command selects.
  public enum DefaultTool: String, CaseIterable, Codable, Sendable {
    case pen, highlighter, partialEraser, strokeEraser
  }

  /// Whether the line's width follows the pressure; when off, every stroke has full width.
  public var pressureSensitivity: Bool
  /// The lowest pressure used, from 0 to 1: a lighter touch counts as this.
  public var minimumPressure: Double
  /// The factor applied to the reported pressure, from 0.1 to 5, to suit a light or heavy hand.
  public var pressureMultiplier: Double
  /// How points are averaged.
  public var smoothing: Smoothing
  /// How many of the latest points are averaged, from 2 to 20.
  public var smoothingBuffer: Int
  /// The distance, in points, a point must be from the last kept one to be kept: 0 keeps all.
  public var deadzone: Double
  /// Whether quick, tiny strokes are dropped as accidental touches.
  public var filtersShortStrokes: Bool
  /// The longest stroke dropped by the filter, in points.
  public var filterLength: Double
  /// The longest stroke dropped by the filter, in seconds.
  public var filterDuration: Double
  /// The pointer shown over the page.
  public var cursor: CursorStyle
  /// The tool the Default Tool command selects.
  public var defaultTool: DefaultTool
  /// Whether resizing a selection keeps the width of its strokes; when off, widths scale with it.
  public var preservesLineWidth: Bool

  /// Creates settings; the defaults match Xournal++'s.
  public init(
    pressureSensitivity: Bool = true, minimumPressure: Double = 0.05,
    pressureMultiplier: Double = 1, smoothing: Smoothing = .none, smoothingBuffer: Int = 4,
    deadzone: Double = 0, filtersShortStrokes: Bool = false, filterLength: Double = 2.83,
    filterDuration: Double = 0.15, cursor: CursorStyle = .dot, defaultTool: DefaultTool = .pen,
    preservesLineWidth: Bool = true
  ) {
    self.pressureSensitivity = pressureSensitivity
    self.minimumPressure = min(max(minimumPressure, 0), 1)
    self.pressureMultiplier = min(max(pressureMultiplier, 0.1), 5)
    self.smoothing = smoothing
    self.smoothingBuffer = min(max(smoothingBuffer, 2), 20)
    self.deadzone = max(deadzone, 0)
    self.filtersShortStrokes = filtersShortStrokes
    self.filterLength = max(filterLength, 0)
    self.filterDuration = max(filterDuration, 0)
    self.cursor = cursor
    self.defaultTool = defaultTool
    self.preservesLineWidth = preservesLineWidth
  }

  /// Decodes settings, keeping the default for any field the saved data lacks.
  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    let base = DrawingSettings()
    self.init(
      pressureSensitivity: try values.decodeIfPresent(Bool.self, forKey: .pressureSensitivity)
        ?? base.pressureSensitivity,
      minimumPressure: try values.decodeIfPresent(Double.self, forKey: .minimumPressure)
        ?? base.minimumPressure,
      pressureMultiplier: try values.decodeIfPresent(Double.self, forKey: .pressureMultiplier)
        ?? base.pressureMultiplier,
      smoothing: try values.decodeIfPresent(Smoothing.self, forKey: .smoothing) ?? base.smoothing,
      smoothingBuffer: try values.decodeIfPresent(Int.self, forKey: .smoothingBuffer)
        ?? base.smoothingBuffer,
      deadzone: try values.decodeIfPresent(Double.self, forKey: .deadzone) ?? base.deadzone,
      filtersShortStrokes: try values.decodeIfPresent(Bool.self, forKey: .filtersShortStrokes)
        ?? base.filtersShortStrokes,
      filterLength: try values.decodeIfPresent(Double.self, forKey: .filterLength)
        ?? base.filterLength,
      filterDuration: try values.decodeIfPresent(Double.self, forKey: .filterDuration)
        ?? base.filterDuration,
      cursor: try values.decodeIfPresent(CursorStyle.self, forKey: .cursor) ?? base.cursor,
      defaultTool: try values.decodeIfPresent(DefaultTool.self, forKey: .defaultTool)
        ?? base.defaultTool,
      preservesLineWidth: try values.decodeIfPresent(Bool.self, forKey: .preservesLineWidth)
        ?? base.preservesLineWidth)
  }

  /// The pressure a stroke records for a reported one.
  ///
  /// - Parameter reported: The device's pressure, from 0 to 1.
  /// - Returns: 1 when pressure sensitivity is off, otherwise the pressure scaled by the
  ///   multiplier and raised to the minimum.
  public func adjustedPressure(_ reported: Double) -> Double {
    guard pressureSensitivity else { return 1 }
    return min(max(reported * pressureMultiplier, minimumPressure), 1)
  }

  /// Steadies a new point with the points before it.
  ///
  /// - Parameter points: The raw points of the stroke so far, the new one last.
  /// - Returns: The new point moved to the average of the latest ones; it keeps its own
  ///   pressure, tilt and time. Unchanged when smoothing is off or there is one point.
  public func smoothed(_ points: [StrokePoint]) -> StrokePoint? {
    guard var newest = points.last else { return nil }
    guard smoothing != .none, points.count > 1 else { return newest }
    let window = points.suffix(smoothingBuffer)
    var total = 0.0
    var x = 0.0
    var y = 0.0
    for (age, point) in window.reversed().enumerated() {
      let sigma = Double(smoothingBuffer) / 2
      let weight = smoothing == .gaussian ? exp(-Double(age * age) / (2 * sigma * sigma)) : 1
      total += weight
      x += point.x * weight
      y += point.y * weight
    }
    newest.x = x / total
    newest.y = y / total
    return newest
  }

  /// Whether a point is far enough from the last kept one to be kept.
  public func keeps(_ point: StrokePoint, after last: StrokePoint?) -> Bool {
    guard let last, deadzone > 0 else { return true }
    return hypot(point.x - last.x, point.y - last.y) >= deadzone
  }

  /// Whether the filter drops a finished stroke as an accidental touch.
  ///
  /// - Parameter stroke: The stroke that was just drawn.
  /// - Returns: `true` when the filter is on and the stroke is both short and quick.
  public func drops(_ stroke: Stroke) -> Bool {
    guard filtersShortStrokes, stroke.duration < filterDuration else { return false }
    var length = 0.0
    for (previous, next) in zip(stroke.points, stroke.points.dropFirst()) {
      length += hypot(next.x - previous.x, next.y - previous.y)
    }
    return length < filterLength
  }
}
