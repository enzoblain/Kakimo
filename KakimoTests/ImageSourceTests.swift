import AppKit
import Testing

@testable import Kakimo

/// Reads pictures from a pasteboard, as paste and drop do.
@MainActor
struct ImageSourceTests {
  private func pasteboard() -> NSPasteboard {
    NSPasteboard(name: NSPasteboard.Name("app.kakimo.tests.\(UUID().uuidString)"))
  }

  private func tiff() throws -> Data {
    let image = NSImage(size: NSSize(width: 20, height: 10), flipped: false) { rect in
      NSColor.red.setFill()
      rect.fill()
      return true
    }
    return try #require(image.tiffRepresentation)
  }

  @Test func aCopiedPictureIsStoredAsPNG() throws {
    let board = pasteboard()
    board.setData(try tiff(), forType: .tiff)
    #expect(ImageSource.hasImage(on: board))
    let data = try #require(ImageSource.image(on: board))
    #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
  }

  @Test func aPNGOnTheClipboardKeepsItsBytes() throws {
    let board = pasteboard()
    let png = try #require(
      NSBitmapImageRep(data: try tiff())?.representation(using: .png, properties: [:]))
    board.setData(png, forType: .png)
    #expect(ImageSource.image(on: board) == png)
  }

  @Test func textIsNotAPicture() {
    let board = pasteboard()
    board.setString("hello", forType: .string)
    #expect(!ImageSource.hasImage(on: board))
    #expect(ImageSource.image(on: board) == nil)
  }
}
