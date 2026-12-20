import Foundation
import PDFKit
import Testing

@testable import KakimoKit

@MainActor
struct ExportCommandTests {
  private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  @Test func exportsADocumentToPDF() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let source = folder.appendingPathComponent("doc.kakimo")
    let document = Document()
    document.addPage()
    try DocumentContents(document).fileWrapper().write(
      to: source, options: .atomic, originalContentsURL: nil)
    let output = folder.appendingPathComponent("out.pdf")

    try ExportCommand.run(arguments: [source.path, "--pdf", output.path])

    let pdf = try #require(PDFDocument(url: output))
    #expect(pdf.pageCount == 2)
  }

  @Test func rejectsMissingOutput() {
    #expect(throws: ExportCommand.Failure.self) {
      try ExportCommand.run(arguments: ["doc.kakimo"])
    }
  }

  @Test func rejectsADocumentThatDoesNotExist() {
    #expect(throws: ExportCommand.Failure.self) {
      try ExportCommand.run(arguments: ["/nonexistent.kakimo", "--pdf", "/tmp/x.pdf"])
    }
  }

  @Test func rejectsUnknownOptions() {
    #expect(throws: ExportCommand.Failure.self) {
      try ExportCommand.run(arguments: ["doc.kakimo", "--png", "x"])
    }
  }
}
