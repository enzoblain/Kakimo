import Foundation

/// The image formats of an image export.
public enum ImageFormat: String, CaseIterable, Hashable, Sendable {
  case png, svg

  /// The file name extension.
  public var fileExtension: String { rawValue }
}

/// One image file an export produced.
public struct ExportedImage: Sendable {
  /// The file name, with its extension.
  public let name: String
  /// The file's bytes.
  public let data: Data
}

extension ImageExporter {
  /// Renders the images of a document export: one per selected page, or several per page when
  /// layers are exported separately.
  ///
  /// - Parameters:
  ///   - document: The document.
  ///   - format: PNG or SVG.
  ///   - options: The pages, the paper, the resolution and, with ``ExportOptions/progressiveLayers``,
  ///     one cumulative image per layer.
  ///   - layersAlone: One image per layer holding that layer's strokes alone; ignored when
  ///     `options` asks for progressive layers.
  /// - Returns: The files in page order, or `nil` if no page is selected or an image cannot be
  ///   made.
  @MainActor
  public static func images(
    of document: Document, format: ImageFormat, options: ExportOptions = ExportOptions(),
    layersAlone: Bool = false
  ) -> [ExportedImage]? {
    let indices = options.pageIndices(count: document.pages.count)
    guard !indices.isEmpty else { return nil }
    var files: [ExportedImage] = []
    for index in indices {
      let page = document.pages[index]
      let pdfPage = document.pdfPage(of: page)
      let stem = "\(localized("Page")) \(index + 1)"
      var jobs: [(name: String, scope: ImageExportScope)] = [(stem, .page)]
      if options.progressiveLayers || layersAlone {
        jobs = page.layers.enumerated().map { offset, layer in
          let name = "\(stem) - \(offset + 1) \(safeName(layer.name))"
          return (name, options.progressiveLayers ? .layersThrough(layer.id) : .layer(layer.id))
        }
      }
      for job in jobs {
        let name = "\(job.name).\(format.fileExtension)"
        switch format {
        case .png:
          guard
            let data = png(
              of: page, pdfPage: pdfPage, scope: job.scope, scale: options.scale,
              background: options.background, images: document.image(named:),
              formulas: document.formulaPage(named:))
          else { return nil }
          files.append(ExportedImage(name: name, data: data))
        case .svg:
          guard
            let text = svg(
              of: page, pdfPage: pdfPage, scope: job.scope, background: options.background,
              images: document.image(named:), formulas: document.formulaPage(named:))
          else { return nil }
          files.append(ExportedImage(name: name, data: Data(text.utf8)))
        }
      }
    }
    return files
  }

  /// A layer name that is safe to use in a file name.
  private static func safeName(_ name: String) -> String {
    name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
  }
}
