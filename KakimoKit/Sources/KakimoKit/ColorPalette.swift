/// The colors the toolbar offers, as red, green, blue and alpha components.
public enum ColorPalette {
  /// One named color of the palette.
  public struct Swatch: Hashable, Sendable, Codable {
    /// The name shown to the user.
    public let name: String
    /// Red, green, blue and an alpha of 1.
    public let color: [Double]

    /// Creates a swatch.
    ///
    /// - Parameters:
    ///   - name: The name shown to the user.
    ///   - color: Red, green, blue and alpha components from 0 to 1.
    public init(name: String, color: [Double]) {
      self.name = name
      self.color = color
    }
  }

  /// The palette, darkest first, ending with white (useful for the whiteout and for dark pages).
  public static let defaults: [Swatch] = [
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

  /// The default palette, the one the editable palette starts from.
  public static var swatches: [Swatch] { defaults }

  /// Writes a palette as a GIMP palette file (`.gpl`), the format Xournal++ reads.
  ///
  /// - Parameters:
  ///   - swatches: The colors, in order.
  ///   - name: The palette's name.
  /// - Returns: The file's text.
  public static func gpl(_ swatches: [Swatch], name: String = "Kakimo") -> String {
    var lines = ["GIMP Palette", "Name: \(name)", "#"]
    for swatch in swatches {
      let channels = swatch.color.prefix(3).map { String(Int(($0 * 255).rounded())) }
      lines.append(channels.joined(separator: "\t") + "\t" + swatch.name)
    }
    return lines.joined(separator: "\n") + "\n"
  }

  /// Reads a GIMP palette file.
  ///
  /// - Parameter text: The file's text.
  /// - Returns: The colors in order, or `nil` when the text is not a GIMP palette or holds no
  ///   color. A color without a name is called by its hexadecimal value.
  public static func parseGPL(_ text: String) -> [Swatch]? {
    let lines = text.split(whereSeparator: \.isNewline).map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    guard lines.first == "GIMP Palette" else { return nil }
    var result: [Swatch] = []
    for line in lines.dropFirst()
    where !line.isEmpty && !line.hasPrefix("#") && !line.hasPrefix("Name:")
      && !line.hasPrefix("Columns:")
    {
      let fields = line.split(maxSplits: 3, whereSeparator: { $0 == " " || $0 == "\t" })
      guard fields.count >= 3, let r = Int(fields[0]), let g = Int(fields[1]),
        let b = Int(fields[2]), [r, g, b].allSatisfy({ (0...255).contains($0) })
      else { continue }
      let name =
        fields.count > 3
        ? fields[3].trimmingCharacters(in: .whitespaces)
        : String(format: "#%02X%02X%02X", r, g, b)
      result.append(
        Swatch(name: name, color: [Double(r) / 255, Double(g) / 255, Double(b) / 255, 1]))
    }
    return result.isEmpty ? nil : result
  }
}
