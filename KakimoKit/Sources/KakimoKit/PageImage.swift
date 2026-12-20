import CoreGraphics
import Foundation
import ImageIO

/// A picture placed on a page. The bytes live in the document's attachments, untouched, so the
/// original resolution survives saving and exporting; the page only says where to show them.
public struct PageImage: Identifiable, Hashable, Sendable, Codable {
  /// Identifies the image on its page.
  public let id: UUID
  /// The file name of the picture in the document's attachments.
  public var attachment: String
  /// Where the picture is drawn, in the page's coordinates (points, origin at the top left).
  /// Its shape is the picture's own unless the user stretched it.
  public var rect: CGRect
  /// The address the picture opens when clicked, or `nil`.
  public var link: String?
  /// The rotation around the center of ``rect``, in radians, clockwise on screen.
  public var angle: Double

  /// The smallest upright rectangle holding the picture once rotated.
  public var frame: CGRect { rect.rotatedBounds(by: angle) }

  /// Creates a placed picture.
  ///
  /// - Parameters:
  ///   - id: The identity; a new one by default.
  ///   - attachment: The file name of the picture in the document's attachments.
  ///   - rect: Where it is drawn, in page coordinates.
  ///   - link: The address it opens when clicked.
  ///   - angle: The rotation around its center, in radians.
  public init(
    id: UUID = UUID(), attachment: String, rect: CGRect, link: String? = nil, angle: Double = 0
  ) {
    self.id = id
    self.attachment = attachment
    self.rect = rect
    self.link = link
    self.angle = angle
  }
}

/// A corner of a picture, which can be dragged to resize it.
public enum ImageCorner: CaseIterable, Sendable {
  case topLeft, topRight, bottomRight, bottomLeft
}

extension PageImage {
  /// Where a corner sits, in page coordinates.
  ///
  /// - Parameter corner: The corner.
  /// - Returns: Its position.
  public func position(of corner: ImageCorner) -> CGPoint {
    switch corner {
    case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
    case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
    case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
    case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
    }
  }

  /// The corner under a point.
  ///
  /// - Parameters:
  ///   - point: A position in page coordinates.
  ///   - tolerance: The reach of a corner, in points.
  /// - Returns: The nearest corner within reach, or `nil`.
  public func corner(at point: CGPoint, tolerance: Double) -> ImageCorner? {
    ImageCorner.allCases
      .map { ($0, hypot(position(of: $0).x - point.x, position(of: $0).y - point.y)) }
      .filter { $0.1 <= tolerance }
      .min { $0.1 < $1.1 }?.0
  }

  /// The rectangle that dragging a corner produces: the opposite corner stays where it is.
  /// The rectangle never flips and never gets a side under ``ImageRenderer/minimumSide``.
  ///
  /// - Parameters:
  ///   - corner: The dragged corner.
  ///   - point: Where the pointer is now, in page coordinates.
  ///   - keepsAspectRatio: Whether the picture keeps its shape; the larger of the two scales
  ///     the pointer asks for wins, so the corner follows it on both axes.
  /// - Returns: The new rectangle.
  public func rect(
    dragging corner: ImageCorner, to point: CGPoint, keepsAspectRatio: Bool
  ) -> CGRect {
    let movesLeft = corner == .topLeft || corner == .bottomLeft
    let movesTop = corner == .topLeft || corner == .topRight
    let anchor = CGPoint(x: movesLeft ? rect.maxX : rect.minX, y: movesTop ? rect.maxY : rect.minY)
    let minimum = ImageRenderer.minimumSide
    var width = max((movesLeft ? anchor.x - point.x : point.x - anchor.x), minimum)
    var height = max((movesTop ? anchor.y - point.y : point.y - anchor.y), minimum)
    if keepsAspectRatio, rect.width > 0, rect.height > 0 {
      let scale = max(
        width / rect.width, height / rect.height, minimum / rect.width,
        minimum / rect.height)
      width = rect.width * scale
      height = rect.height * scale
    }
    return CGRect(
      x: movesLeft ? anchor.x - width : anchor.x, y: movesTop ? anchor.y - height : anchor.y,
      width: width, height: height)
  }
}

/// Reads and draws the pictures of a page.
public enum ImageRenderer {
  /// The smallest side an image keeps when it is resized, in points, so it never vanishes.
  public static let minimumSide: CGFloat = 8

  /// Decodes a picture at its full resolution.
  ///
  /// - Parameter data: The bytes of a PNG, JPEG, HEIC, TIFF or any other format ImageIO reads.
  /// - Returns: The image, or `nil` if the data is not a picture.
  public static func decode(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }

  /// The file name extension that matches a picture's format.
  ///
  /// - Parameter data: The bytes of the picture.
  /// - Returns: `png`, `jpg`, `heic`, `tiff` or `gif`; `img` for another format.
  static func fileExtension(of data: Data) -> String {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let type = CGImageSourceGetType(source) as String?
    else { return "img" }
    switch type {
    case "public.png": return "png"
    case "public.jpeg": return "jpg"
    case "public.heic": return "heic"
    case "public.tiff": return "tiff"
    case "com.compuserve.gif": return "gif"
    default: return "img"
    }
  }

  /// Draws pictures, in order, each stretched over its rectangle.
  ///
  /// - Parameters:
  ///   - images: The pictures to draw.
  ///   - source: Finds the decoded picture of an attachment name; a picture it cannot find is
  ///     skipped, so a missing attachment never blocks the page.
  ///   - context: The context to draw into, with the page's top-left orientation.
  public static func draw(
    _ images: [PageImage], source: (String) -> CGImage?, in context: CGContext
  ) {
    for image in images {
      guard let picture = source(image.attachment) else { continue }
      context.saveGState()
      context.rotate(around: CGPoint(x: image.rect.midX, y: image.rect.midY), by: image.angle)
      // CGContext.draw puts the picture's top at the rectangle's maximum y, which is the
      // bottom in a top-left context; flip around the rectangle to keep it upright.
      context.translateBy(x: image.rect.minX, y: image.rect.maxY)
      context.scaleBy(x: 1, y: -1)
      context.interpolationQuality = .high
      context.draw(picture, in: CGRect(origin: .zero, size: image.rect.size))
      context.restoreGState()
    }
  }
}

extension CGRect {
  /// Whether every component is a finite number.
  var isFiniteRect: Bool {
    [origin.x, origin.y, size.width, size.height].allSatisfy(\.isFinite)
  }
}
