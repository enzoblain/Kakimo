import Foundation
import KakimoKit
import PDFKit
import Testing

/// Runs the `kakimo` command-line tool from the built app bundle, where the app's Embed Command
/// Line Tool phase puts it, to check it ships, exports and exits with the documented statuses.
@MainActor
struct BundledToolTests {
  private var tool: URL {
    Bundle.main.bundleURL.appending(path: "Contents/Helpers/kakimo")
  }

  /// What one run of the tool printed and returned.
  private struct Run {
    var status: Int32
    var output: String
    var error: String
  }

  /// Runs the tool. Standard error goes to a file rather than a pipe, so a long message cannot
  /// fill the pipe and stall the tool while the test waits for it.
  private func run(_ arguments: [String]) throws -> Run {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let errorURL = folder.appending(path: "stderr")
    FileManager.default.createFile(atPath: errorURL.path, contents: nil)
    let errorHandle = try FileHandle(forWritingTo: errorURL)
    let process = Process()
    process.executableURL = tool
    process.arguments = arguments
    let output = Pipe()
    process.standardOutput = output
    process.standardError = errorHandle
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try errorHandle.close()
    return Run(
      status: process.terminationStatus, output: String(decoding: data, as: UTF8.self),
      error: try String(contentsOf: errorURL, encoding: .utf8))
  }

  private func makeFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  @Test func shipsInTheAppBundle() {
    #expect(FileManager.default.isExecutableFile(atPath: tool.path))
  }

  @Test func printsItsHelp() throws {
    let result = try run(["--help"])
    #expect(result.status == 0)
    #expect(result.output.contains("Usage: kakimo export"))
  }

  @Test func exitsWithAUsageErrorWithoutArguments() throws {
    let result = try run([])
    #expect(result.status == 2)
    #expect(result.error.contains("Usage: kakimo export"))
  }

  @Test func exportsADocument() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let document = Document()
    document.addPage()
    let package = folder.appending(path: "doc.kakimo")
    try DocumentContents(document).fileWrapper().write(
      to: package, options: .atomic, originalContentsURL: nil)
    let output = folder.appending(path: "out.pdf")

    let result = try run(["export", package.path, "--pdf", output.path])

    #expect(result.status == 0)
    #expect(result.error.isEmpty)
    #expect(PDFDocument(url: output)?.pageCount == 2)
  }

  @Test func failsOnACorruptedDocument() throws {
    let folder = try makeFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let package = folder.appending(path: "broken.kakimo")
    try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: package.appending(path: "document.json"))
    let output = folder.appending(path: "out.pdf")

    let result = try run(["export", package.path, "--pdf", output.path])

    #expect(result.status == 1)
    #expect(result.error.contains("it is not a Kakimo document"))
    #expect(!FileManager.default.fileExists(atPath: output.path))
  }
}
