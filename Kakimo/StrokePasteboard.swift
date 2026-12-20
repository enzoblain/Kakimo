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
    return pasteboard.setData(data, forType: type)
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
