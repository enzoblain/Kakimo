import Foundation

/// The `kakimo export` command: reads a document package and writes it as a flattened PDF.
///
/// The logic lives here, not in the tool's `main`, so tests can run it without a process.
public enum ExportCommand {
  /// What the command prints for `--help` and after a usage error.
  public static let usage = "Usage: kakimo export <document.kakimo> --pdf <output.pdf>"

  /// A failure the tool reports on standard error before exiting with a non-zero status.
  public struct Failure: Error, Equatable, CustomStringConvertible {
    /// The message shown to the user.
    public let description: String
  }

  /// Runs the command.
  ///
  /// - Parameter arguments: The arguments after `export`.
  /// - Throws: ``Failure`` if the arguments are wrong, the document cannot be read or the
  ///   output cannot be written.
  @MainActor
  public static func run(arguments: [String]) throws {
    var input: String?
    var pdfOutput: String?
    var rest = arguments[...]
    while let argument = rest.popFirst() {
      if argument == "--pdf" {
        guard let value = rest.popFirst() else { throw Failure(description: usage) }
        pdfOutput = value
      } else if argument.hasPrefix("-") || input != nil {
        throw Failure(description: "Unexpected argument \(argument).\n\(usage)")
      } else {
        input = argument
      }
    }
    guard let input, let pdfOutput else { throw Failure(description: usage) }

    let document: Document
    do {
      let wrapper = try FileWrapper(url: URL(fileURLWithPath: input), options: .immediate)
      document = Document(contents: try DocumentContents(fileWrapper: wrapper))
    } catch let error as DocumentFormatError {
      throw Failure(description: "\(input) cannot be opened: \(error).")
    } catch {
      throw Failure(description: "\(input) cannot be read: \(error.localizedDescription)")
    }
    guard let data = PDFExporter.export(document) else {
      throw Failure(description: "The PDF could not be created.")
    }
    do {
      try data.write(to: URL(fileURLWithPath: pdfOutput), options: .atomic)
    } catch {
      throw Failure(description: "\(pdfOutput) cannot be written: \(error.localizedDescription)")
    }
  }
}
