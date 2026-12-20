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

/// The export dialog's extra controls: the pages, the paper and the layer behavior of an
/// export, as in Xournal++'s export dialog.
@MainActor
final class ExportAccessory {
  /// The view to set as a panel's accessory.
  let view = NSStackView()
  private let range = NSTextField()
  private let background = NSPopUpButton()
  private let dpi = NSTextField()
  private let progressive = NSButton(
    checkboxWithTitle: String(localized: "Layers progressively"), target: nil, action: nil)
  private let layersAlone = NSButton(
    checkboxWithTitle: String(localized: "Each layer on its own"), target: nil, action: nil)
  private let pageCount: Int

  /// Builds the controls.
  ///
  /// - Parameters:
  ///   - pageCount: The number of pages in the document, to check the page range against.
  ///   - format: The image format of the export, `nil` for a PDF; a PDF has no resolution and
  ///     no per-layer images.
  init(pageCount: Int, format: ImageFormat?) {
    self.pageCount = pageCount
    range.placeholderString = String(localized: "All pages, or such as 1-3,5")
    range.widthAnchor.constraint(equalToConstant: 200).isActive = true
    background.addItems(withTitles: [
      String(localized: "Paper and PDF"), String(localized: "No ruling"),
      String(localized: "No background"),
    ])
    dpi.stringValue = String(Int(ExportOptions.defaultDPI))
    dpi.widthAnchor.constraint(equalToConstant: 60).isActive = true
    progressive.toolTip = String(
      localized: "One output per layer, each adding a layer to the previous one")
    layersAlone.toolTip = String(localized: "One image per layer holding that layer's ink alone")

    view.orientation = .vertical
    view.alignment = .leading
    view.spacing = 8
    view.edgeInsets = NSEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
    view.addArrangedSubview(row(String(localized: "Pages:"), range))
    view.addArrangedSubview(row(String(localized: "Background:"), background))
    if format == .png {
      view.addArrangedSubview(row(String(localized: "Resolution (dpi):"), dpi))
    }
    view.addArrangedSubview(progressive)
    if format != nil { view.addArrangedSubview(layersAlone) }
  }

  private func row(_ title: String, _ control: NSView) -> NSStackView {
    let row = NSStackView(views: [NSTextField(labelWithString: title), control])
    row.spacing = 8
    return row
  }

  /// Whether each layer is written as its own image.
  var writesLayersAlone: Bool { layersAlone.state == .on }

  /// The options the controls describe.
  ///
  /// - Returns: The options, or `nil` if the page range or the resolution is not valid; the
  ///   caller then says so.
  func options() -> ExportOptions? {
    guard let pages = ExportOptions.parsePageRange(range.stringValue, count: pageCount),
      let resolution = Double(dpi.stringValue), resolution >= 1, resolution <= 2400
    else { return nil }
    let all = range.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
    return ExportOptions(
      pages: all ? nil : pages,
      background: [.all, .noRuling, .none][max(background.indexOfSelectedItem, 0)],
      dpi: resolution, progressiveLayers: progressive.state == .on)
  }
}

/// Exports a document to a flattened PDF file or to images, and prints it.
@MainActor
enum DocumentExport {
  /// The image formats of an image export.
  typealias ImageFormat = KakimoKit.ImageFormat

  /// The document's name for the proposed file names: the one in the window's title, or
  /// "Untitled" for a document not saved yet.
  private static var documentName: String {
    NSDocumentController.shared.currentDocument?.displayName ?? String(localized: "Untitled")
  }

  /// Runs a panel as a sheet on the frontmost window, or as a panel when there is none.
  private static func run(_ panel: NSSavePanel) async -> Bool {
    guard let window = NSApp.keyWindow else { return panel.runModal() == .OK }
    return await withCheckedContinuation { continuation in
      panel.beginSheetModal(for: window) { continuation.resume(returning: $0 == .OK) }
    }
  }

  /// Asks where to save and what to keep, then writes the document as a PDF with its
  /// annotations flattened.
  static func savePDF(of document: KakimoKit.Document) async {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = documentName + ".pdf"
    let accessory = ExportAccessory(pageCount: document.pages.count, format: nil)
    panel.accessoryView = accessory.view
    guard await run(panel), let url = panel.url else { return }
    guard let options = accessory.options() else {
      showFailure(invalidOptionsMessage)
      return
    }
    guard let data = PDFExporter.export(document, options: options) else {
      showFailure(String(localized: "Kakimo could not create the PDF."))
      return
    }
    do {
      try data.write(to: url, options: .atomic)
    } catch {
      showFailure(String(localized: "Kakimo could not save the PDF: \(error.localizedDescription)"))
    }
  }

  private static var invalidOptionsMessage: String {
    String(
      localized:
        "The pages or the resolution are not valid. Use pages such as 1-3,5 within the document, and a resolution from 1 to 2400 dpi."
    )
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

  /// Asks for a folder and what to keep, then writes one image per selected page, or several
  /// per page when layers are exported separately.
  static func saveImages(of document: KakimoKit.Document, format: ImageFormat) async {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt = String(localized: "Export")
    panel.message = String(
      localized: "Choose the folder that will receive the images of \(documentName).")
    let accessory = ExportAccessory(pageCount: document.pages.count, format: format)
    panel.accessoryView = accessory.view
    guard await run(panel), let folder = panel.url else { return }
    guard let options = accessory.options() else {
      showFailure(invalidOptionsMessage)
      return
    }
    guard
      let files = ImageExporter.images(
        of: document, format: format, options: options, layersAlone: accessory.writesLayersAlone)
    else {
      showFailure(String(localized: "Kakimo could not create the images."))
      return
    }
    do {
      for file in files {
        try file.data.write(to: folder.appendingPathComponent(file.name), options: .atomic)
      }
    } catch {
      showFailure(
        String(localized: "Kakimo could not save the images: \(error.localizedDescription)"))
    }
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
