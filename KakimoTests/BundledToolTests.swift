import Foundation
import Testing

/// Runs the `kakimo` command-line tool from the built app bundle, where the app's Embed Command
/// Line Tool phase puts it, to check it ships and exits with the documented statuses.
struct BundledToolTests {
  private var tool: URL {
    Bundle.main.bundleURL.appending(path: "Contents/Helpers/kakimo")
  }

  /// Runs the tool and returns its exit status and standard output.
  private func run(_ arguments: [String]) throws -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = tool
    process.arguments = arguments
    let output = Pipe()
    process.standardOutput = output
    process.standardError = Pipe()
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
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
    #expect(try run([]).status == 2)
  }

  @Test func failsOnACorruptedDocument() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let package = folder.appending(path: "broken.kakimo")
    try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: package.appending(path: "document.json"))
    let output = folder.appending(path: "out.pdf")

    #expect(try run(["export", package.path, "--pdf", output.path]).status == 1)
    #expect(!FileManager.default.fileExists(atPath: output.path))
  }
}
