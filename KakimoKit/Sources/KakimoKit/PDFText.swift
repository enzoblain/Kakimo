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
  /// Selects the text between two points, as dragging the pointer over a page does.
  ///
  /// - Parameters:
  ///   - page: The page of the PDF, in PDFKit's model.
  ///   - drawing: The same page, in the model that draws it, which gives the page's fitting.
  ///   - size: The size of the document page, in points.
  ///   - start: Where the drag began, in page coordinates.
  ///   - end: Where the drag is, in page coordinates.
  /// - Returns: The selected text, or `nil` if the drag covers none.
  public static func select(
    on page: PDFPage, drawing: CGPDFPage, size: PageSize, from start: CGPoint, to end: CGPoint
  ) -> PDFTextSelection? {
    let toPage = pageTransform(of: drawing, size: size)
    guard abs(toPage.a * toPage.d - toPage.b * toPage.c) > 1e-9 else { return nil }
    let toPDF = toPage.inverted()
    guard
      let selection = page.selection(
        from: start.applying(toPDF), to: end.applying(toPDF)),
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
