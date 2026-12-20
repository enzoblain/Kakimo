import AppKit
import KakimoKit
import SwiftUI
import UniformTypeIdentifiers

/// The File menu's image commands of the focused document window.
struct ImageActions {
  /// Asks for a picture file and places it on the current page.
  var insert: () -> Void
  /// Lets the user drag an area of the screen and places it on the current page.
  var screenshot: () -> Void
  /// Asks for the address the selected picture opens; `nil` when no picture is selected.
  var editLink: (() -> Void)?
}

private struct ImageActionsKey: FocusedValueKey {
  typealias Value = ImageActions
}

extension FocusedValues {
  /// The focused window's image commands, `nil` when no document is focused.
  var imageActions: ImageActions? {
    get { self[ImageActionsKey.self] }
    set { self[ImageActionsKey.self] = newValue }
  }
}

/// Finds pictures to put on a page: in a file, on the clipboard, in a drop, or on the screen.
@MainActor
enum ImageSource {
  /// Asks the user for a picture file.
  ///
  /// - Returns: The file's bytes as they are, or `nil` if the user cancelled or the file could
  ///   not be read.
  static func chooseFile() -> Data? {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url else { return nil }
    return try? Data(contentsOf: url)
  }

  /// The picture on a pasteboard, for a paste or a drop.
  ///
  /// A picture file keeps its bytes; a picture copied from an app (a TIFF) is stored as PNG,
  /// which is lossless and much smaller.
  ///
  /// - Parameter pasteboard: The clipboard or the drag's pasteboard.
  /// - Returns: The bytes of a picture, or `nil` if the pasteboard holds none.
  static func image(on pasteboard: NSPasteboard) -> Data? {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [
      .urlReadingContentsConformToTypes: [UTType.image.identifier]
    ]
    if let url = (pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL])?
      .first, let data = try? Data(contentsOf: url)
    {
      return data
    }
    if let data = pasteboard.data(forType: .png) { return data }
    if let tiff = pasteboard.data(forType: .tiff) {
      return NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) ?? tiff
    }
    return nil
  }

  /// Whether a pasteboard holds a picture.
  static func hasImage(on pasteboard: NSPasteboard) -> Bool {
    pasteboard.canReadObject(
      forClasses: [NSURL.self],
      options: [.urlReadingContentsConformToTypes: [UTType.image.identifier]])
      || pasteboard.availableType(from: [.png, .tiff]) != nil
  }

  /// Lets the user select an area of the screen with the system's own tool.
  ///
  /// - Parameter completion: Called on the main actor with the PNG of the area, or `nil` if the
  ///   user cancelled (Escape) or macOS refused the capture, for instance without the Screen
  ///   Recording permission.
  static func captureArea(completion: @escaping @MainActor (Data?) -> Void) {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("kakimo-capture-\(UUID().uuidString).png")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    // -i: select an area, -x: no shutter sound.
    process.arguments = ["-i", "-x", file.path]
    process.terminationHandler = { _ in
      let data = try? Data(contentsOf: file)
      try? FileManager.default.removeItem(at: file)
      Task { @MainActor in completion(data) }
    }
    do {
      try process.run()
    } catch {
      completion(nil)
    }
  }
}
