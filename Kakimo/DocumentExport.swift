import AppKit
import KakimoKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// The File menu's export and print commands of the focused document window.
struct ExportActions {
  var exportPDF: () -> Void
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
      showFailure("Kakimo could not create the PDF.")
      return
    }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = "Untitled.pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try data.write(to: url, options: .atomic)
    } catch {
      showFailure("Kakimo could not save the PDF: \(error.localizedDescription)")
    }
  }

  /// Opens the print panel on the flattened document, one sheet per page at its own size.
  static func printDocument(_ document: KakimoKit.Document) {
    guard let data = PDFExporter.export(document), let pdf = PDFDocument(data: data),
      let operation = pdf.printOperation(
        for: NSPrintInfo.shared, scalingMode: .pageScaleDownToFit, autoRotate: true)
    else {
      showFailure("Kakimo could not prepare the document for printing.")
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
