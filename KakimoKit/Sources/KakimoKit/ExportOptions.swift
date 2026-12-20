import Foundation

/// What an export keeps of a page's paper.
public enum ExportBackground: String, CaseIterable, Hashable, Sendable {
  /// The paper as it shows: its color, its pattern or the PDF page behind it.
  case all
  /// The paper's color and the PDF page, without the ruled, grid or dotted pattern.
  case noRuling
  /// No paper at all: transparent in images, nothing under the ink in a PDF.
  case none
}

/// The choices of an export, as in Xournal++'s export dialog and command line.
public struct ExportOptions: Hashable, Sendable {
  /// The pages to export, as zero-based indices in document order, or `nil` for every page.
  public var pages: [Int]?
  /// What to keep of the paper.
  public var background: ExportBackground
  /// The resolution of PNG images, in dots per inch. A point is 1/72 inch.
  public var dpi: Double
  /// Whether a page with several layers becomes one output per layer, each adding a layer to
  /// the previous one, instead of one output for the whole page: the way to build a PDF that
  /// reveals a page layer by layer in a presentation.
  public var progressiveLayers: Bool

  /// The resolution of a PNG when none is asked: 2 pixels per point.
  public static let defaultDPI = 144.0

  /// Creates options.
  ///
  /// - Parameters:
  ///   - pages: Zero-based page indices to export, `nil` for all of them.
  ///   - background: What to keep of the paper. Defaults to all of it.
  ///   - dpi: The PNG resolution, between 1 and 2400. Defaults to 144.
  ///   - progressiveLayers: Whether to export a page layer by layer, cumulatively.
  public init(
    pages: [Int]? = nil, background: ExportBackground = .all, dpi: Double = defaultDPI,
    progressiveLayers: Bool = false
  ) {
    self.pages = pages
    self.background = background
    self.dpi = min(max(dpi.isFinite ? dpi : Self.defaultDPI, 1), 2400)
    self.progressiveLayers = progressiveLayers
  }

  /// The pixels per point of a PNG at ``dpi``.
  public var scale: Double { dpi / 72 }

  /// The indices of the pages to export in a document of `count` pages, in document order and
  /// without repeats; those outside the document are dropped.
  public func pageIndices(count: Int) -> [Int] {
    guard let pages else { return Array(0..<count) }
    return Array(Set(pages.filter { $0 >= 0 && $0 < count })).sorted()
  }

  /// Reads a page range such as `1-3,5` or `7-`: one-based pages, ranges with both ends
  /// included, an open end meaning "to the last page".
  ///
  /// - Parameters:
  ///   - text: The range. Blank means every page.
  ///   - count: The number of pages in the document.
  /// - Returns: The zero-based indices in document order, or `nil` if the text is not a range
  ///   or names a page outside `1...count`.
  public static func parsePageRange(_ text: String, count: Int) -> [Int]? {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    if trimmed.isEmpty { return Array(0..<count) }
    var result = Set<Int>()
    for part in trimmed.split(separator: ",", omittingEmptySubsequences: false) {
      let ends = part.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
      guard let first = ends.first, !first.isEmpty || !ends[ends.count - 1].isEmpty
      else { return nil }
      if ends.count == 1 {
        guard let page = Int(first), (1...max(count, 1)).contains(page), page <= count
        else { return nil }
        result.insert(page - 1)
      } else {
        let low = first.isEmpty ? 1 : Int(first)
        let high = ends[1].isEmpty ? count : Int(ends[1])
        guard let low, let high, low >= 1, high <= count, low <= high else { return nil }
        result.formUnion((low - 1)..<high)
      }
    }
    return result.sorted()
  }
}
