import CoreGraphics

/// How selected PDF text is marked, as Xournal++ does it: with ordinary strokes, so a mark can
/// be selected, moved, restyled and erased like any other ink.
public enum TextMarkup: Sendable {
  /// A wide marker stroke through the middle of each line.
  case highlight
  /// A line under each line of text.
  case underline
  /// A line through the middle of each line of text.
  case strikethrough

  /// The strokes that mark lines of text.
  ///
  /// - Parameters:
  ///   - rects: One rectangle per line of text, in page coordinates.
  ///   - pen: The style to mark with: the highlighter's for a highlight, the pen's for the
  ///     lines. A highlight is as thick as its line whatever the pen's width.
  /// - Returns: One stroke per line, none for an empty rectangle.
  public func strokes(for rects: [CGRect], pen: Pen) -> [Stroke] {
    rects.filter { !$0.isEmpty }.map { rect in
      var style = pen
      let y: Double
      switch self {
      case .highlight:
        style.kind = .highlighter
        style.width = rect.height
        style.minimumPressureWidth = 1
        y = rect.midY
      case .underline:
        style.kind = .pen
        style.minimumPressureWidth = 1
        y = rect.maxY - style.width
      case .strikethrough:
        style.kind = .pen
        style.minimumPressureWidth = 1
        y = rect.midY
      }
      return Stroke(
        points: [StrokePoint(x: rect.minX, y: y), StrokePoint(x: rect.maxX, y: y)], pen: style)
    }
  }
}
