import CoreGraphics

/// How a document's pages are arranged on the canvas.
public enum PageLayout: Hashable, Sendable {
  /// One page per row, stacked vertically.
  case single
  /// Two pages side by side per row, as an open book.
  case pairs
  /// All pages in one row, scrolled horizontally.
  case horizontal
  /// A fixed number of pages per row; counts below 1 are treated as 1.
  case columns(Int)
  /// A fixed number of rows; the pages fill rows left to right, so the
  /// number of columns follows from the page count. Counts below 1 are treated as 1.
  case rows(Int)

  /// The most columns the user can ask for.
  public static let maximumColumns = 6

  /// Whether the pages sit in one row that scrolls sideways.
  public var scrollsHorizontally: Bool { self == .horizontal }

  /// Returns the page indices of each row, in reading order.
  ///
  /// - Parameter count: The number of pages in the document.
  /// - Returns: The rows; every index from 0 to `count - 1` appears exactly once.
  public func rows(pageCount count: Int) -> [[Int]] {
    PageArrangement(layout: self).rows(pageCount: count)
  }

  /// The number of pages in a full row of a document of `count` pages.
  func pagesPerRow(pageCount count: Int) -> Int {
    switch self {
    case .single: 1
    case .pairs: 2
    case .horizontal: max(1, count)
    case .columns(let n): max(1, n)
    case .rows(let n): max(1, (count + max(1, n) - 1) / max(1, n))
    }
  }

  /// Returns the size of the box that holds pages side by side, at 100 %.
  ///
  /// Pages of different sizes share the row's height, so the box is as tall as the tallest.
  ///
  /// - Parameters:
  ///   - sizes: The sizes of the pages in one row.
  ///   - spacing: The gap between neighbouring pages, in points.
  /// - Returns: The row's size, in points.
  public static func rowSize(of sizes: [PageSize], spacing: Double) -> PageSize {
    let gaps = spacing * Double(max(0, sizes.count - 1))
    return PageSize(
      width: sizes.reduce(0) { $0 + $1.width } + gaps,
      height: sizes.map(\.height).max() ?? 0)
  }
}

/// A page layout with the reading-order options of Xournal++'s View ▸ Layout menu.
public struct PageArrangement: Hashable, Sendable {
  /// How many pages share a row.
  public var layout: PageLayout
  /// Empty cells before the first page, so a cover can sit alone in a pair layout; clamped to
  /// leave room for at least one page in the first row.
  public var firstPageOffset: Int
  /// Whether each row reads from right to left.
  public var rightToLeft: Bool
  /// Whether the rows run from the bottom of the canvas up.
  public var bottomToTop: Bool

  /// Creates an arrangement; every option is off by default.
  public init(
    layout: PageLayout = .single, firstPageOffset: Int = 0, rightToLeft: Bool = false,
    bottomToTop: Bool = false
  ) {
    self.layout = layout
    self.firstPageOffset = firstPageOffset
    self.rightToLeft = rightToLeft
    self.bottomToTop = bottomToTop
  }

  /// Returns the page indices of each row, top to bottom and left to right on screen.
  ///
  /// - Parameter count: The number of pages in the document.
  /// - Returns: The rows; every index from 0 to `count - 1` appears exactly once.
  public func rows(pageCount count: Int) -> [[Int]] {
    guard count > 0 else { return [] }
    let perRow = layout.pagesPerRow(pageCount: count)
    // A single page per row or one strip has no cell to leave empty.
    let offset = perRow > 1 && layout != .horizontal ? min(max(0, firstPageOffset), perRow - 1) : 0
    var rows: [[Int]] = []
    var start = 0
    var capacity = perRow - offset
    while start < count {
      rows.append(Array(start..<min(start + capacity, count)))
      start += capacity
      capacity = perRow
    }
    if rightToLeft { rows = rows.map { $0.reversed() } }
    if bottomToTop { rows.reverse() }
    return rows
  }
}

extension PageLayout {
  /// A short text that names the layout, to save it between launches.
  public var storageKey: String {
    switch self {
    case .single: "single"
    case .pairs: "pairs"
    case .horizontal: "horizontal"
    case .columns(let count): "columns:\(count)"
    case .rows(let count): "rows:\(count)"
    }
  }

  /// Rebuilds a layout from its ``storageKey``.
  ///
  /// - Parameter storageKey: The saved text; the initializer fails when it names no layout.
  public init?(storageKey: String) {
    let parts = storageKey.split(separator: ":")
    switch (parts.first, parts.count > 1 ? Int(parts[1]) : nil) {
    case ("single", nil): self = .single
    case ("pairs", nil): self = .pairs
    case ("horizontal", nil): self = .horizontal
    case ("columns", let count?): self = .columns(count)
    case ("rows", let count?): self = .rows(count)
    default: return nil
    }
  }
}
