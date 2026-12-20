import AppKit
import KakimoKit

/// Copies strokes and objects to and from the system clipboard, so they can be pasted into
/// another page, another document or another window.
enum StrokePasteboard {
  /// The clipboard type holding the copied selection as JSON.
  static let type = NSPasteboard.PasteboardType("app.kakimo.strokes")

  /// Whether the clipboard holds copied strokes or objects.
  static func hasStrokes(in pasteboard: NSPasteboard = .general) -> Bool {
    pasteboard.data(forType: type) != nil
  }

  /// Replaces the clipboard's content with strokes and objects.
  ///
  /// - Parameters:
  ///   - clipboard: The content to copy.
  ///   - pasteboard: The clipboard to write to.
  /// - Returns: Whether the strokes were written.
  @discardableResult
  static func write(_ clipboard: StrokeClipboard, to pasteboard: NSPasteboard = .general) -> Bool {
    guard let data = try? JSONEncoder().encode(clipboard) else { return false }
    pasteboard.clearContents()
    guard pasteboard.setData(data, forType: type) else { return false }
    // Other apps get the ink as a picture, as Xournal++ offers its selection as an image.
    if let png = png(of: clipboard.strokes) { pasteboard.setData(png, forType: .png) }
    return true
  }

  /// The strokes drawn on white at twice their size, cropped to their ink.
  ///
  /// - Parameter strokes: The strokes, in drawing order.
  /// - Returns: PNG data, or `nil` for no visible ink.
  static func png(of strokes: [Stroke]) -> Data? {
    var box: StrokeBounds?
    for stroke in strokes {
      guard let bounds = stroke.bounds else { continue }
      let margin = stroke.pen.width / 2
      let widened = StrokeBounds(
        minX: bounds.minX - margin, minY: bounds.minY - margin, maxX: bounds.maxX + margin,
        maxY: bounds.maxY + margin)
      box = box.map { $0.union(widened) } ?? widened
    }
    guard let box, box.width > 0, box.height > 0,
      let image = StrokeRenderer.makeImage(
        size: PageSize(width: box.width, height: box.height), scale: 2,
        draw: { context in
          context.translateBy(x: -box.minX, y: -box.minY)
          for stroke in strokes { StrokeRenderer.draw(stroke, pen: stroke.pen, in: context) }
        })
    else { return nil }
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
  }

  /// Reads the strokes and objects on the clipboard. A bare list of strokes, as earlier
  /// versions copied, is read too.
  ///
  /// - Parameter pasteboard: The clipboard to read.
  /// - Returns: The content, or `nil` if it holds none or it cannot be read.
  static func read(from pasteboard: NSPasteboard = .general) -> StrokeClipboard? {
    guard let data = pasteboard.data(forType: type) else { return nil }
    let decoder = JSONDecoder()
    let clipboard =
      (try? decoder.decode(StrokeClipboard.self, from: data))
      ?? (try? decoder.decode([Stroke].self, from: data)).map { StrokeClipboard(strokes: $0) }
    guard let clipboard, !clipboard.isEmpty else { return nil }
    return clipboard
  }
}
