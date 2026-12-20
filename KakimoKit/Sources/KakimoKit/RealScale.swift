/// The arithmetic of real-scale display: turns a calibration measured on screen into the zoom
/// at which a page shows at its printed size.
public enum RealScale {
  /// Millimetres in one inch.
  private static let millimetresPerInch = 25.4
  /// Points in one inch of page, the unit of ``PageSize``.
  private static let pageDotsPerInch = 72.0

  /// Returns the screen points per physical inch from a bar the user matched to a ruler.
  ///
  /// - Parameters:
  ///   - barLength: The length of the on-screen bar, in screen points.
  ///   - referenceMillimetres: The physical length that bar was matched to.
  /// - Returns: Screen points per inch, or `nil` when either value is not positive.
  public static func screenPointsPerInch(barLength: Double, referenceMillimetres: Double)
    -> Double?
  {
    guard barLength > 0, referenceMillimetres > 0 else { return nil }
    return barLength / referenceMillimetres * millimetresPerInch
  }

  /// Returns the zoom factor at which one page point measures 1/72 inch on this screen.
  ///
  /// - Parameter screenPointsPerInch: The calibrated screen points per inch.
  /// - Returns: The zoom factor, limited to ``Zoom``'s range; `nil` when not calibrated.
  public static func zoom(screenPointsPerInch: Double) -> Double? {
    guard screenPointsPerInch > 0 else { return nil }
    return Zoom.clamped(screenPointsPerInch / pageDotsPerInch)
  }

  /// Returns the on-screen length of a physical length at the given zoom.
  ///
  /// - Parameters:
  ///   - millimetres: The physical length to show.
  ///   - zoom: The current zoom factor.
  /// - Returns: The length, in screen points, of that length of page.
  public static func length(millimetres: Double, atZoom zoom: Double) -> Double {
    millimetres / millimetresPerInch * pageDotsPerInch * zoom
  }
}
