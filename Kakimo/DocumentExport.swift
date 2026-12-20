import AppKit
import KakimoKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// The File menu's export and print commands of the focused document window.
struct ExportActions {
  var exportPDF: () -> Void
  var exportPNG: () -> Void
  var exportSVG: () -> Void
  var printDocument: () -> Void
}

private struct ExportActionsKey: FocusedValueKey {
  typealias Value = ExportActions
}

extension FocusedValues {
  /// The focused window's export and print commands, `nil` when no document is focused.
  var exportActions: ExportActions? {
    get { self[ExportActionsKey.self] }
    set { self[ExportActionsKey.self] = newValue }
  }
}

/// Exports a document to a flattened PDF file and prints it.
@MainActor
enum DocumentExport {
  /// Asks where to save, then writes the document as a PDF with its annotations flattened.
  static func savePDF(of document: KakimoKit.Document) {
    guard let data = PDFExporter.export(document) else {
      showFailure(String(localized: "Kakimo could not create the PDF."))
      return
    }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = String(localized: "Untitled") + ".pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try data.write(to: url, options: .atomic)
    } catch {
      showFailure(String(localized: "Kakimo could not save the PDF: \(error.localizedDescription)"))
    }
  }

  /// The image formats of an image export.
  enum ImageFormat {
    case png, svg

    var fileExtension: String { self == .png ? "png" : "svg" }
  }

  /// Asks for a PDF, then appends its pages to the end of the document.
  static func appendPDF(to document: KakimoKit.Document) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf]
    panel.allowsMultipleSelection = false
    panel.prompt = String(localized: "Append")
    panel.message = String(localized: "Choose the PDF whose pages go at the end of the document.")
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try document.appendPDF(try Data(contentsOf: url))
    } catch {
      showFailure(
        String(localized: "Kakimo could not append the PDF: \(error.localizedDescription)"))
    }
  }

  /// Asks for a folder, then writes one image per page, or one per layer of each page when the
  /// user ticks "Layer by layer".
  static func saveImages(of document: KakimoKit.Document, format: ImageFormat) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt = String(localized: "Export")
    panel.message = String(localized: "Choose the folder that will receive one image per page.")
    let layerBox = NSButton(
      checkboxWithTitle: String(localized: "Layer by layer"), target: nil, action: nil)
    panel.accessoryView = layerBox
    guard panel.runModal() == .OK, let folder = panel.url else { return }
    let byLayer = layerBox.state == .on

    do {
      for (index, page) in document.pages.enumerated() {
        let pdfPage = document.pdfPage(of: page)
        let stem = String(localized: "Page \(index + 1)")
        let jobs: [(name: String, scope: ImageExportScope)] =
          byLayer
          ? page.layers.enumerated().map {
            ("\(stem) - \($0.offset + 1) \(safeName($0.element.name))", .layer($0.element.id))
          } : [(stem, .page)]
        for job in jobs {
          let url = folder.appendingPathComponent(job.name).appendingPathExtension(
            format.fileExtension)
          switch format {
          case .png:
            guard
              let data = ImageExporter.png(
                of: page, pdfPage: pdfPage, scope: job.scope, images: document.image(named:),
                formulas: document.formulaPage(named:))
            else { throw ExportError.render(job.name) }
            try data.write(to: url, options: .atomic)
          case .svg:
            guard let text = ImageExporter.svg(of: page, pdfPage: pdfPage, scope: job.scope)
            else { throw ExportError.render(job.name) }
            try text.write(to: url, atomically: true, encoding: .utf8)
          }
        }
      }
    } catch ExportError.render(let name) {
      showFailure(String(localized: "Kakimo could not create the image for \(name)."))
    } catch {
      showFailure(
        String(localized: "Kakimo could not save the images: \(error.localizedDescription)"))
    }
  }

  private enum ExportError: Error {
    case render(String)
  }

  /// A layer name that is safe to use in a file name.
  private static func safeName(_ name: String) -> String {
    name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
  }

  /// Opens the print panel on the flattened document, one sheet per page at its own size.
  static func printDocument(_ document: KakimoKit.Document) {
    guard let data = PDFExporter.export(document), let pdf = PDFDocument(data: data),
      let operation = pdf.printOperation(
        for: NSPrintInfo.shared, scalingMode: .pageScaleDownToFit, autoRotate: true)
    else {
      showFailure(String(localized: "Kakimo could not prepare the document for printing."))
      return
    }
    operation.run()
  }

  private static func showFailure(_ message: String) {
    let alert = NSAlert()
    alert.messageText = message
    alert.runModal()
  }
}
