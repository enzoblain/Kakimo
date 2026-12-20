/// The colors the toolbar offers, as red, green, blue and alpha components.
public enum ColorPalette {
  /// One named color of the palette.
  public struct Swatch: Hashable, Sendable {
    /// The name shown to the user.
    public let name: String
    /// Red, green, blue and an alpha of 1.
    public let color: [Double]
  }

  /// The palette, darkest first, ending with white (useful for the whiteout and for dark pages).
  public static let swatches: [Swatch] = [
    Swatch(name: "Black", color: [0, 0, 0, 1]),
    Swatch(name: "Gray", color: [0.5, 0.5, 0.5, 1]),
    Swatch(name: "Blue", color: [0.1, 0.25, 0.85, 1]),
    Swatch(name: "Light Blue", color: [0.2, 0.7, 1, 1]),
    Swatch(name: "Green", color: [0, 0.6, 0.15, 1]),
    Swatch(name: "Light Green", color: [0.5, 0.9, 0.2, 1]),
    Swatch(name: "Yellow", color: [1, 0.9, 0, 1]),
    Swatch(name: "Orange", color: [1, 0.55, 0, 1]),
    Swatch(name: "Red", color: [0.9, 0.1, 0.1, 1]),
    Swatch(name: "Magenta", color: [0.9, 0.2, 0.7, 1]),
    Swatch(name: "White", color: [1, 1, 1, 1]),
  ]
}
