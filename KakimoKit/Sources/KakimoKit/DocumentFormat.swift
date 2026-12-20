import Foundation

/// The Kakimo file format: a package (a folder shown as one file) holding the document as JSON
/// and its attachments as plain files. The full specification is `docs/file-format.md`.
public enum DocumentFormat {
  /// The file name extension of a Kakimo document.
  public static let fileExtension = "kakimo"

  /// The format version this build writes. It reads every version up to this one and refuses
  /// later ones, which may hold elements it would silently drop on the next save.
  public static let currentVersion = 8

  /// The name of the JSON file inside the package.
  static let contentsName = "document.json"

  /// The name of the folder of attachments inside the package.
  static let attachmentsName = "attachments"

  /// The value of the `format` key, which tells a Kakimo document from other JSON.
  static let formatIdentifier = "kakimo"

  /// Values in a stroke's flat `points` array per point: x, y, pressure, tiltX, tiltY, time.
  static let valuesPerPoint = 6
}

/// Why a document could not be saved or opened.
public enum DocumentFormatError: Error, Equatable, Sendable {
  /// The file is not a package with a `document.json` file.
  case notADocument
  /// The document was written by a later format version than this build reads.
  case unsupportedVersion(Int)
  /// The JSON is malformed or breaks a rule of the format; the text says which.
  case corrupted(String)
  /// An attachment's name is not a valid file name in the package.
  case invalidAttachmentName(String)
  /// The data is not a readable PDF with at least one page.
  case notAPDF
  /// A value cannot be written as JSON, such as a coordinate that is not a number.
  case unencodableValue
}

extension DocumentContents {
  /// Writes the contents as a package. Needs no actor, so a save can run on any thread.
  ///
  /// The result is meant for `NSDocument.fileWrapper(ofType:)` or
  /// `FileWrapper.write(to:options:originalContentsURL:)`.
  ///
  /// - Returns: A directory file wrapper with `document.json` and, when the document has
  ///   attachments, an `attachments` folder.
  /// - Throws: ``DocumentFormatError/invalidAttachmentName(_:)`` if an attachment name is not
  ///   a valid file name, ``DocumentFormatError/unencodableValue`` if a value is not finite.
  public func fileWrapper() throws -> FileWrapper {
    for name in attachments.keys where !Self.isValidAttachmentName(name) {
      throw DocumentFormatError.invalidAttachmentName(name)
    }
    let encoder = JSONEncoder()
    // Sorted keys make saving the same document twice produce the same bytes.
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let json: Data
    do {
      json = try encoder.encode(DocumentFile(self))
    } catch {
      throw DocumentFormatError.unencodableValue
    }
    var children = [DocumentFormat.contentsName: FileWrapper(regularFileWithContents: json)]
    if !attachments.isEmpty {
      let files = attachments.mapValues { FileWrapper(regularFileWithContents: $0) }
      children[DocumentFormat.attachmentsName] = FileWrapper(directoryWithFileWrappers: files)
    }
    return FileWrapper(directoryWithFileWrappers: children)
  }

  /// Reads and checks a package. Needs no actor, so a document can be read on any thread and
  /// handed to the main actor afterwards with ``Document/init(contents:undoManager:)``.
  ///
  /// - Parameter fileWrapper: The package, as `NSDocument.read(from:ofType:)` or
  ///   `FileWrapper(url:options:)` give it.
  /// - Throws: ``DocumentFormatError/notADocument`` if it is not a Kakimo package,
  ///   ``DocumentFormatError/unsupportedVersion(_:)`` if a later version wrote it,
  ///   ``DocumentFormatError/corrupted(_:)`` if its contents break the format.
  public init(fileWrapper: FileWrapper) throws {
    guard fileWrapper.isDirectory,
      let json = fileWrapper.fileWrappers?[DocumentFormat.contentsName]?.regularFileContents
    else { throw DocumentFormatError.notADocument }

    // The header is read on its own first, so that a later version is reported as such
    // rather than as a corrupted file when its body no longer matches this build's schema.
    let decoder = JSONDecoder()
    let header: DocumentFile.Header
    do {
      header = try decoder.decode(DocumentFile.Header.self, from: json)
    } catch {
      throw DocumentFormatError.notADocument
    }
    guard header.format == DocumentFormat.formatIdentifier else {
      throw DocumentFormatError.notADocument
    }
    guard header.version <= DocumentFormat.currentVersion else {
      throw DocumentFormatError.unsupportedVersion(header.version)
    }
    guard header.version >= 1 else {
      throw DocumentFormatError.corrupted("version \(header.version) does not exist")
    }

    let file: DocumentFile
    do {
      file = try decoder.decode(DocumentFile.self, from: json)
    } catch {
      throw DocumentFormatError.corrupted(String(describing: error))
    }

    var attachments: [String: Data] = [:]
    if let folder = fileWrapper.fileWrappers?[DocumentFormat.attachmentsName] {
      guard folder.isDirectory else {
        throw DocumentFormatError.corrupted("attachments is not a folder")
      }
      for (name, child) in folder.fileWrappers ?? [:] where !name.hasPrefix(".") {
        // Hidden files are skipped: Finder adds `.DS_Store` to packages a user opens.
        guard child.isRegularFile, let data = child.regularFileContents else {
          throw DocumentFormatError.corrupted("attachment \(name) is not a file")
        }
        attachments[name] = data
      }
    }

    guard !file.pages.isEmpty else { throw DocumentFormatError.corrupted("no page") }
    self.init(
      pages: try file.pages.map { try $0.page(version: header.version) }, attachments: attachments)
  }

  /// Whether a name can be an attachment's file name: one path component, not hidden.
  static func isValidAttachmentName(_ name: String) -> Bool {
    !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains(":")
      && !name.contains("\0")
  }
}

/// The JSON representation of a document, version 7.
struct DocumentFile: Codable {
  /// The keys every version keeps, read before the rest of the file.
  struct Header: Decodable {
    var format: String
    var version: Int
  }

  struct PageFile: Codable {
    var width: Double
    var height: Double
    var activeLayer: UUID
    var layers: [LayerFile]
    /// Required from version 2; version 1 files have none and open on plain white paper.
    var background: BackgroundFile?
    /// Version 3 and later; absent on a page without a PDF background.
    var pdf: PDFFile?
    /// Version 4 and later; absent on a page without highlights.
    var highlights: [HighlightFile]?
    /// Version 6 and later; absent on a page without text boxes.
    var texts: [TextFile]?
    /// Version 6 and later; absent on a page without pictures.
    var images: [ImageFile]?
    /// Version 6 and later; absent on a page without formulas.
    var latex: [LatexFile]?
  }

  struct LatexFile: Codable {
    var id: UUID
    var source: String
    var packages: [String]
    /// x, y, width, height.
    var rect: [Double]
    var color: [Double]
    var fontSize: Double
    /// The cached PDF.
    var attachment: String
    /// Version 7 and later; absent when upright.
    var angle: Double?
  }

  struct TextFile: Codable {
    var id: UUID
    var text: String
    var x: Double
    var y: Double
    var width: Double
    var font: String
    var size: Double
    var bold: Bool
    var alignment: TextBox.Alignment
    var color: [Double]
    /// Absent on a box without a link.
    var link: String?
    /// Version 7 and later; absent when not italic.
    var italic: Bool?
    /// Version 7 and later; absent when upright.
    var angle: Double?
  }

  struct ImageFile: Codable {
    var id: UUID
    var attachment: String
    /// x, y, width, height.
    var rect: [Double]
    /// Absent on a picture without a link.
    var link: String?
    /// Version 7 and later; absent when upright.
    var angle: Double?
  }

  struct HighlightFile: Codable {
    var id: UUID
    /// Each rectangle as x, y, width, height.
    var rects: [[Double]]
    var color: [Double]
  }

  struct PDFFile: Codable {
    var attachment: String
    var page: Int
  }

  struct BackgroundFile: Codable {
    var style: PageBackground.Style
    var paperColor: [Double]
    var lineColor: [Double]
    var spacing: Double
    /// Version 8 and later; absent means the paper is shown.
    var hidden: Bool?
  }

  struct LayerFile: Codable {
    var id: UUID
    var name: String
    var visible: Bool
    var strokes: [StrokeFile]
  }

  struct StrokeFile: Codable {
    /// Six values per point, flat, which keeps the file about half the size of an array of
    /// objects with repeated keys.
    var points: [Double]
    /// Required from version 5; older strokes have none and open with the standard pen.
    var pen: PenFile?
    /// Required from version 5; older strokes have none and open as freehand strokes.
    var polyline: Bool?
  }

  struct PenFile: Codable {
    var kind: Pen.Kind
    var color: [Double]
    var width: Double
    var minimumPressureWidth: Double
    var dash: Pen.Dash
    var fill: Double

    init(_ pen: Pen) {
      kind = pen.kind
      color = pen.color
      width = pen.width
      minimumPressureWidth = pen.minimumPressureWidth
      dash = pen.dash
      fill = pen.fill
    }
  }

  var format: String
  var version: Int
  var pages: [PageFile]

  init(_ contents: DocumentContents) {
    format = DocumentFormat.formatIdentifier
    version = DocumentFormat.currentVersion
    pages = contents.pages.map { page in
      PageFile(
        width: page.size.width, height: page.size.height, activeLayer: page.activeLayerID,
        layers: page.layers.map { layer in
          LayerFile(
            id: layer.id, name: layer.name, visible: layer.isVisible,
            strokes: layer.strokes.map { stroke in
              StrokeFile(
                points: stroke.points.flatMap {
                  [$0.x, $0.y, $0.pressure, $0.tiltX, $0.tiltY, $0.time]
                },
                pen: PenFile(stroke.pen), polyline: stroke.isPolyline
              )
            })
        },
        background: BackgroundFile(
          style: page.background.style, paperColor: page.background.paperColor,
          lineColor: page.background.lineColor, spacing: page.background.spacing,
          hidden: page.background.isHidden ? true : nil),
        pdf: page.pdf.map { PDFFile(attachment: $0.attachment, page: $0.index) },
        highlights: page.highlights.isEmpty
          ? nil
          : page.highlights.map { highlight in
            HighlightFile(
              id: highlight.id,
              rects: highlight.rects.map {
                [$0.origin.x, $0.origin.y, $0.size.width, $0.size.height]
              }, color: highlight.color)
          },
        texts: page.textBoxes.isEmpty
          ? nil
          : page.textBoxes.map { box in
            TextFile(
              id: box.id, text: box.text, x: box.x, y: box.y, width: box.width,
              font: box.fontName, size: box.size, bold: box.isBold, alignment: box.alignment,
              color: box.color, link: box.link, italic: box.isItalic ? true : nil,
              angle: box.angle == 0 ? nil : box.angle)
          },
        images: page.images.isEmpty
          ? nil
          : page.images.map {
            ImageFile(
              id: $0.id, attachment: $0.attachment,
              rect: [$0.rect.origin.x, $0.rect.origin.y, $0.rect.width, $0.rect.height],
              link: $0.link, angle: $0.angle == 0 ? nil : $0.angle)
          },
        latex: page.formulas.isEmpty
          ? nil
          : page.formulas.map {
            LatexFile(
              id: $0.id, source: $0.source, packages: $0.packages,
              rect: [$0.rect.origin.x, $0.rect.origin.y, $0.rect.width, $0.rect.height],
              color: $0.color, fontSize: $0.fontSize, attachment: $0.attachment,
              angle: $0.angle == 0 ? nil : $0.angle)
          })
    }
  }
}

extension DocumentFile.PageFile {
  /// Builds the page, checking the rules the JSON schema alone does not enforce.
  ///
  /// - Parameter version: The format version of the file, which says whether the page must
  ///   have a background and its strokes a pen and a polyline flag.
  /// - Returns: The page, on plain paper when a version 1 file gives no background.
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the page breaks a rule of the format.
  func page(version: Int) throws -> DocumentContents.PageContents {
    guard width.isFinite, height.isFinite, width > 0, height > 0 else {
      throw DocumentFormatError.corrupted("page size \(width) × \(height) is not positive")
    }
    guard !layers.isEmpty else { throw DocumentFormatError.corrupted("page without layer") }
    guard Set(layers.map(\.id)).count == layers.count else {
      throw DocumentFormatError.corrupted("two layers of a page share an id")
    }
    let layers = try layers.map { layer in
      Layer(
        id: layer.id, name: layer.name, isVisible: layer.visible,
        strokes: try layer.strokes.map { try $0.stroke(version: version) })
    }
    let pageBackground: PageBackground
    if let background {
      pageBackground = try background.background()
    } else if version >= 2 {
      throw DocumentFormatError.corrupted("page without background")
    } else {
      pageBackground = .plain
    }
    var pdfReference: PDFPageReference?
    if let pdf {
      guard pdf.page >= 0 else { throw DocumentFormatError.corrupted("negative PDF page") }
      guard DocumentContents.isValidAttachmentName(pdf.attachment) else {
        throw DocumentFormatError.corrupted("PDF attachment name \(pdf.attachment) is invalid")
      }
      pdfReference = PDFPageReference(attachment: pdf.attachment, index: pdf.page)
    }
    let highlights = try (self.highlights ?? []).map { try $0.highlight() }
    let textBoxes = try (texts ?? []).map { try $0.textBox() }
    let images = try (self.images ?? []).map { try $0.image() }
    let formulas = try (latex ?? []).map { try $0.formula() }
    return DocumentContents.PageContents(
      size: PageSize(width: width, height: height), background: pageBackground, layers: layers,
      activeLayerID: activeLayer, pdf: pdfReference, highlights: highlights,
      textBoxes: textBoxes, images: images, formulas: formulas)
  }
}

extension DocumentFile.LatexFile {
  /// Builds the placed formula.
  ///
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the attachment name is invalid, the
  ///   rectangle is not four finite numbers with a positive size, the color does not have four
  ///   components or the font size is not a positive number.
  func formula() throws -> PageFormula {
    guard DocumentContents.isValidAttachmentName(attachment) else {
      throw DocumentFormatError.corrupted("formula attachment name \(attachment) is invalid")
    }
    guard rect.count == 4, rect.allSatisfy(\.isFinite), rect[2] > 0, rect[3] > 0 else {
      throw DocumentFormatError.corrupted("formula with a malformed rectangle")
    }
    guard color.count == 4, color.allSatisfy(\.isFinite), fontSize.isFinite, fontSize > 0 else {
      throw DocumentFormatError.corrupted("formula with a malformed color or font size")
    }
    return PageFormula(
      id: id, source: source, packages: packages,
      rect: CGRect(x: rect[0], y: rect[1], width: rect[2], height: rect[3]), color: color,
      fontSize: fontSize, attachment: attachment, angle: try DocumentFile.validated(angle))
  }
}

extension DocumentFile.ImageFile {
  /// Builds the placed picture.
  ///
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the attachment name is invalid or the
  ///   rectangle is not four finite numbers with a positive width and height.
  func image() throws -> PageImage {
    guard DocumentContents.isValidAttachmentName(attachment) else {
      throw DocumentFormatError.corrupted("image attachment name \(attachment) is invalid")
    }
    guard rect.count == 4, rect.allSatisfy(\.isFinite), rect[2] > 0, rect[3] > 0 else {
      throw DocumentFormatError.corrupted("image with a malformed rectangle")
    }
    return PageImage(
      id: id, attachment: attachment,
      rect: CGRect(x: rect[0], y: rect[1], width: rect[2], height: rect[3]),
      link: try ObjectLink.validated(link), angle: try DocumentFile.validated(angle))
  }
}

extension DocumentFile.HighlightFile {
  /// Builds the highlight.
  ///
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if a rectangle does not have four
  ///   components, the color does not have four, or a value is not a finite number.
  func highlight() throws -> Highlight {
    guard rects.allSatisfy({ $0.count == 4 }), color.count == 4 else {
      throw DocumentFormatError.corrupted("highlight with a malformed rectangle or color")
    }
    guard (rects.flatMap { $0 } + color).allSatisfy(\.isFinite) else {
      throw DocumentFormatError.corrupted("highlight with a value that is not a finite number")
    }
    return Highlight(
      id: id, rects: rects.map { CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) },
      color: color)
  }
}

extension DocumentFile.TextFile {
  /// Builds the text box.
  ///
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the color does not have four
  ///   components or a value is not a finite number.
  func textBox() throws -> TextBox {
    guard color.count == 4 else {
      throw DocumentFormatError.corrupted("text box color without four components")
    }
    guard (color + [x, y, width, size, angle ?? 0]).allSatisfy(\.isFinite) else {
      throw DocumentFormatError.corrupted("text box with a value that is not a finite number")
    }
    return TextBox(
      id: id, text: text, x: x, y: y, width: width, fontName: font, size: size, isBold: bold,
      alignment: alignment, color: color, link: try ObjectLink.validated(link),
      isItalic: italic ?? false, angle: angle ?? 0)
  }
}

extension DocumentFile.BackgroundFile {
  /// Builds the background. Components outside 0...1 and a spacing under 2 points are clamped
  /// as ``PageBackground`` does for any value.
  ///
  /// - Returns: The background.
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if a color does not have four components
  ///   or a value is not a finite number.
  func background() throws -> PageBackground {
    guard paperColor.count == 4, lineColor.count == 4 else {
      throw DocumentFormatError.corrupted("background color without four components")
    }
    guard (paperColor + lineColor + [spacing]).allSatisfy(\.isFinite) else {
      throw DocumentFormatError.corrupted("background with a value that is not a finite number")
    }
    return PageBackground(
      style: style, paperColor: paperColor, lineColor: lineColor, spacing: spacing,
      isHidden: hidden ?? false)
  }
}

extension DocumentFile.PenFile {
  /// Builds the pen. Components, the pressure share and the fill outside 0...1 and a negative
  /// width are clamped as ``Pen`` does for any value.
  ///
  /// - Returns: The pen.
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the color does not have four
  ///   components or a value is not a finite number.
  func pen() throws -> Pen {
    guard color.count == 4 else {
      throw DocumentFormatError.corrupted("pen color without four components")
    }
    guard (color + [width, minimumPressureWidth, fill]).allSatisfy(\.isFinite) else {
      throw DocumentFormatError.corrupted("pen with a value that is not a finite number")
    }
    return Pen(
      kind: kind, color: color, width: width, minimumPressureWidth: minimumPressureWidth,
      dash: dash, fill: fill)
  }
}

extension DocumentFile.StrokeFile {
  /// Builds the stroke; its points get the same normalization as live input.
  ///
  /// - Parameter version: The format version of the file, which says whether the stroke must
  ///   have a pen and a polyline flag.
  /// - Returns: The stroke, with the standard pen and drawn freehand when a file older than
  ///   version 5 gives no style.
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if the stroke breaks a rule of the format.
  func stroke(version: Int) throws -> Stroke {
    let stride = DocumentFormat.valuesPerPoint
    guard points.count.isMultiple(of: stride) else {
      throw DocumentFormatError.corrupted("stroke with \(points.count) values")
    }
    guard points.allSatisfy(\.isFinite) else {
      throw DocumentFormatError.corrupted("stroke with a value that is not a finite number")
    }
    if version >= 5, pen == nil || polyline == nil {
      throw DocumentFormatError.corrupted("stroke without pen or polyline")
    }
    return Stroke(
      points: Swift.stride(from: 0, to: points.count, by: stride).map { index in
        StrokePoint(
          x: points[index], y: points[index + 1], pressure: points[index + 2],
          tiltX: points[index + 3], tiltY: points[index + 4], time: points[index + 5])
      },
      pen: try pen?.pen() ?? .standard, isPolyline: polyline ?? false)
  }
}

extension DocumentFile {
  /// Checks a rotation read from a file.
  ///
  /// - Throws: ``DocumentFormatError/corrupted(_:)`` if it is not a finite number.
  /// - Returns: The angle in radians, 0 when absent.
  static func validated(_ angle: Double?) throws -> Double {
    guard let angle else { return 0 }
    guard angle.isFinite else {
      throw DocumentFormatError.corrupted("object with a rotation that is not a finite number")
    }
    return angle
  }
}
