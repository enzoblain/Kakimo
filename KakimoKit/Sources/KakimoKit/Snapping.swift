import Foundation

/// Snaps points to a grid and directions to fixed angle steps, as the shape tools and the
/// set square do when snapping is on.
public enum Snapping {
  /// The default grid spacing, in points (10 mm on paper at 72 points per inch is ~28; half a
  /// centimeter keeps the grid fine enough for diagrams).
  public static let defaultGridSpacing = 14.0
  /// The grid spacing snapping uses on a page, in points.
  ///
  /// Grid and dot papers print their own lattice, from the page's top left corner like the
  /// snapping grid, so snapping uses their spacing and the two grids coincide. Other papers,
  /// and pages showing a PDF (which hides the pattern), use ``defaultGridSpacing``.
  ///
  /// - Parameters:
  ///   - background: The page's paper.
  ///   - showsPDF: Whether a PDF page is drawn as the paper instead of the pattern.
  /// - Returns: The distance between grid lines, in points.
  public static func gridSpacing(for background: PageBackground, showsPDF: Bool = false) -> Double {
    guard !showsPDF else { return defaultGridSpacing }
    switch background.style {
    case .grid, .dots: return background.spacing
    case .plain, .ruled, .ruledWithMargin, .isometric, .isometricDots: return defaultGridSpacing
    }
  }

  /// The rotation step, in radians: 15°.
  public static let angleStep = Double.pi / 12

  /// Moves a point to the nearest grid intersection.
  ///
  /// - Parameters:
  ///   - point: The point to snap; its pressure, tilt and time are kept.
  ///   - spacing: The distance between grid lines, in points. A spacing that is not positive
  ///     leaves the point unchanged.
  /// - Returns: The snapped point.
  public static func snapToGrid(_ point: StrokePoint, spacing: Double) -> StrokePoint {
    guard spacing > 0 else { return point }
    var snapped = point
    snapped.x = (point.x / spacing).rounded() * spacing
    snapped.y = (point.y / spacing).rounded() * spacing
    return snapped
  }

  /// The default grid tolerance, Xournal++'s: a coordinate snaps when it is within half of
  /// half a grid cell of a grid line.
  public static let defaultGridTolerance = 0.5
  /// The default rotation tolerance, Xournal++'s: an angle snaps when it is within 30 % of
  /// half a step of a multiple of the step.
  public static let defaultAngleTolerance = 0.3

  /// Moves each coordinate of a point to the nearest grid line when it is close enough.
  ///
  /// - Parameters:
  ///   - point: The point to snap; its pressure, tilt and time are kept.
  ///   - spacing: The distance between grid lines, in points.
  ///   - tolerance: From 0 to 1, the share of half a cell within which a coordinate snaps; 1
  ///     always snaps, 0 never does.
  /// - Returns: The snapped point.
  public static func snapToGrid(_ point: StrokePoint, spacing: Double, tolerance: Double)
    -> StrokePoint
  {
    guard spacing > 0 else { return point }
    let reach = min(max(tolerance, 0), 1) * spacing / 2
    func snap(_ value: Double) -> Double {
      let line = (value / spacing).rounded() * spacing
      return abs(value - line) <= reach ? line : value
    }
    var snapped = point
    snapped.x = snap(point.x)
    snapped.y = snap(point.y)
    return snapped
  }

  /// Rounds an angle to the nearest multiple of the step when it is close enough.
  ///
  /// - Parameters:
  ///   - angle: The angle, in radians.
  ///   - step: The angle step in radians.
  ///   - tolerance: From 0 to 1, the share of half a step within which the angle snaps.
  /// - Returns: The snapped angle, or `angle` when it is too far from every multiple.
  public static func snapAngle(_ angle: Double, step: Double = angleStep, tolerance: Double)
    -> Double
  {
    guard step > 0 else { return angle }
    let rounded = (angle / step).rounded() * step
    return abs(angle - rounded) <= min(max(tolerance, 0), 1) * step / 2 ? rounded : angle
  }

  /// Rotates `point` around `anchor` to the nearest multiple of the angle step, keeping its
  /// distance from the anchor.
  ///
  /// - Parameters:
  ///   - point: The point to snap; its pressure, tilt and time are kept.
  ///   - anchor: The fixed end of the segment, such as where a line drag started.
  ///   - step: The angle step in radians; a step that is not positive leaves the point as is.
  /// - Returns: The snapped point.
  public static func snapAngle(
    _ point: StrokePoint, around anchor: StrokePoint, step: Double = angleStep
  ) -> StrokePoint {
    guard step > 0 else { return point }
    let dx = point.x - anchor.x
    let dy = point.y - anchor.y
    let length = (dx * dx + dy * dy).squareRoot()
    guard length > 0 else { return point }
    let angle = (atan2(dy, dx) / step).rounded() * step
    var snapped = point
    snapped.x = anchor.x + length * cos(angle)
    snapped.y = anchor.y + length * sin(angle)
    return snapped
  }

  /// Rounds an angle to the nearest multiple of the step, in radians.
  public static func snapAngle(_ angle: Double, step: Double = angleStep) -> Double {
    guard step > 0 else { return angle }
    return (angle / step).rounded() * step
  }
}
