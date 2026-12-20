import AppKit
import KakimoKit

/// Copies strokes to and from the system clipboard, so they can be pasted into another page,
/// another document or another window.
enum StrokePasteboard {
  /// The clipboard type holding strokes as JSON.
  static let type = NSPasteboard.PasteboardType("app.kakimo.strokes")

  /// Whether the clipboard holds strokes.
  static func hasStrokes(in pasteboard: NSPasteboard = .general) -> Bool {
    pasteboard.data(forType: type) != nil
  }

  /// Replaces the clipboard's content with strokes.
  ///
  /// - Parameters:
  ///   - clipboard: The strokes to copy.
  ///   - pasteboard: The clipboard to write to.
  /// - Returns: Whether the strokes were written.
  @discardableResult
  static func write(_ clipboard: StrokeClipboard, to pasteboard: NSPasteboard = .general) -> Bool {
    guard let data = try? JSONEncoder().encode(clipboard.strokes) else { return false }
    pasteboard.clearContents()
    return pasteboard.setData(data, forType: type)
  }

  /// Reads the strokes on the clipboard.
  ///
  /// - Parameter pasteboard: The clipboard to read.
  /// - Returns: The strokes, or `nil` if it holds none or they cannot be read.
  static func read(from pasteboard: NSPasteboard = .general) -> StrokeClipboard? {
    guard let data = pasteboard.data(forType: type),
      let strokes = try? JSONDecoder().decode([Stroke].self, from: data), !strokes.isEmpty
    else { return nil }
    return StrokeClipboard(strokes: strokes)
  }
}
