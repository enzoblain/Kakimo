import CoreGraphics
import Foundation

/// The links of text boxes and pictures: which addresses are accepted and how they reach a PDF.
public enum ObjectLink {
  /// The schemes a link may use. Others, such as `file:` or app-specific ones, are refused so a
  /// shared document cannot make a click launch something unexpected.
  public static let allowedSchemes: Set<String> = ["http", "https", "mailto"]

  /// Cleans what a user typed into an address that can be stored and opened.
  ///
  /// Surrounding spaces are removed, and an address with no scheme is read as a web address
  /// (`example.com` becomes `https://example.com`).
  ///
  /// - Parameter text: The typed address.
  /// - Returns: The address to store, or `nil` if it is empty, is not a valid URL or uses a
  ///   scheme outside ``allowedSchemes``.
  public static func normalized(_ text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let hasScheme =
      trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil
    let isHostWithPort = trimmed.range(of: "^[^/:]+:[0-9]+", options: .regularExpression) != nil
    let candidate = (hasScheme && !isHostWithPort) ? trimmed : "https://" + trimmed
    guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
      allowedSchemes.contains(scheme)
    else { return nil }
    if scheme != "mailto", url.host(percentEncoded: false)?.isEmpty ?? true { return nil }
    return candidate
  }

  /// The URL a stored link opens.
  ///
  /// - Parameter link: A stored address.
  /// - Returns: Its URL, or `nil` if it is no longer an accepted address.
  public static func url(for link: String?) -> URL? {
    link.flatMap(normalized).flatMap { URL(string: $0) }
  }

  /// Checks an address read from a file.
  ///
  /// - Parameter link: The stored address, if any.
  /// - Returns: The address unchanged, or `nil` when there is none.
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the address is not one ``normalized(_:)``
  ///   would keep as it is.
  static func validated(_ link: String?) throws -> String? {
    guard let link else { return nil }
    guard normalized(link) == link else {
      throw DocumentFormatError.corrupted("link \"\(link)\" is not a valid address")
    }
    return link
  }

  /// Marks the area of every linked object as a clickable link of the PDF page being drawn.
  ///
  /// - Parameters:
  ///   - images: The pictures of the page.
  ///   - textBoxes: The text boxes of the page.
  ///   - pageHeight: The page's height, in points.
  ///   - context: The PDF context, with the page's top-left orientation.
  static func addAnnotations(
    images: [PageImage], textBoxes: [TextBox], pageHeight: Double, in context: CGContext
  ) {
    for (link, rect) in images.map({ ($0.link, $0.frame) })
      + textBoxes.filter({ !$0.text.isEmpty }).map({ ($0.link, $0.frame) })
    {
      // Link areas are taken in PDF space, which ignores the flip the page is drawn with.
      let area = CGRect(
        x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height)
      if let url = url(for: link) { context.setURL(url as CFURL, for: area) }
    }
  }
}
