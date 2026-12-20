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

  /// The most columns the user can ask for.
  public static let maximumColumns = 6

  /// Whether the pages sit in one row that scrolls sideways.
  public var scrollsHorizontally: Bool { self == .horizontal }

  /// Returns the page indices of each row, in reading order.
  ///
  /// - Parameter count: The number of pages in the document.
  /// - Returns: The rows; every index from 0 to `count - 1` appears exactly once.
  public func rows(pageCount count: Int) -> [[Int]] {
    guard count > 0 else { return [] }
    let perRow =
      switch self {
      case .single: 1
      case .pairs: 2
      case .horizontal: count
      case .columns(let n): max(1, n)
      }
    return stride(from: 0, to: count, by: perRow).map { Array($0..<min($0 + perRow, count)) }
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
