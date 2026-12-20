import CoreGraphics
import Foundation
import PDFKit

/// A run of PDF text picked with the pointer.
public struct PDFTextSelection: Hashable, Sendable {
  /// The selected text, lines separated by newlines, ready for the pasteboard.
  public var text: String
  /// One rectangle per selected line, in page coordinates (points, origin at the top left).
  public var rects: [CGRect]
}

/// Selects the text of PDF pages with PDFKit's text layout, which knows reading order, lines
/// and ligatures that raw content-stream parsing would have to rediscover.
public enum PDFText {
  /// How far a click reaches when it selects text.
  public enum Unit: Sendable {
    /// The word under the point (a double click).
    case word
    /// The line of text under the point (a triple click).
    case line
  }

  /// Selects the text between two points, as dragging the pointer over a page does.
  ///
  /// - Parameters:
  ///   - page: The page of the PDF, in PDFKit's model.
  ///   - drawing: The same page, in the model that draws it, which gives the page's fitting.
  ///   - size: The size of the document page, in points.
  ///   - start: Where the drag began, in page coordinates.
  ///   - end: Where the drag is, in page coordinates.
  ///   - rectangle: Whether to take the text inside the rectangle the two points span, instead
  ///     of the text read from one point to the other.
  /// - Returns: The selected text, or `nil` if the drag covers none.
  public static func select(
    on page: PDFPage, drawing: CGPDFPage, size: PageSize, from start: CGPoint, to end: CGPoint,
    rectangle: Bool = false
  ) -> PDFTextSelection? {
    let toPage = pageTransform(of: drawing, size: size)
    guard abs(toPage.a * toPage.d - toPage.b * toPage.c) > 1e-9 else { return nil }
    let toPDF = toPage.inverted()
    let a = start.applying(toPDF)
    let b = end.applying(toPDF)
    let selection =
      rectangle
      ? page.selection(
        for: CGRect(
          x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)))
      : page.selection(from: a, to: b)
    return result(of: selection, on: page, toPage: toPage)
  }

  /// Selects the word or the line of text under a point, as a double or triple click does.
  ///
  /// - Parameters:
  ///   - page: The page of the PDF, in PDFKit's model.
  ///   - drawing: The same page, in the model that draws it, which gives the page's fitting.
  ///   - size: The size of the document page, in points.
  ///   - point: Where the click is, in page coordinates.
  ///   - unit: Whether to take the word or the line.
  /// - Returns: The selected text, or `nil` if there is none under the point.
  public static func select(
    on page: PDFPage, drawing: CGPDFPage, size: PageSize, at point: CGPoint, unit: Unit
  ) -> PDFTextSelection? {
    let toPage = pageTransform(of: drawing, size: size)
    guard abs(toPage.a * toPage.d - toPage.b * toPage.c) > 1e-9 else { return nil }
    let at = point.applying(toPage.inverted())
    let selection = unit == .word ? page.selectionForWord(at: at) : page.selectionForLine(at: at)
    return result(of: selection, on: page, toPage: toPage)
  }

  private static func result(
    of selection: PDFSelection?, on page: PDFPage, toPage: CGAffineTransform
  ) -> PDFTextSelection? {
    guard let selection,
      let text = selection.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    let rects = selection.selectionsByLine().map { $0.bounds(for: page).applying(toPage) }
      .filter { !$0.isEmpty }
    guard !rects.isEmpty else { return nil }
    return PDFTextSelection(text: text.trimmingCharacters(in: .newlines), rects: rects)
  }

  /// The transform from the PDF page's own space to page coordinates (top left origin): the
  /// page's fitting into the page area, then the flip from PDF's bottom-left origin. It is the
  /// chain ``PDFBackground/draw(_:size:in:dirtyRect:)`` applies, so selections line up with
  /// what is on screen.
  private static func pageTransform(of page: CGPDFPage, size: PageSize) -> CGAffineTransform {
    let area = CGRect(x: 0, y: 0, width: size.width, height: size.height)
    let fitting = page.getDrawingTransform(
      .cropBox, rect: area, rotate: 0, preserveAspectRatio: true)
    let flip = CGAffineTransform(translationX: 0, y: size.height).scaledBy(x: 1, y: -1)
    return fitting.concatenating(flip)
  }
}
