import Foundation

/// The `kakimo` command-line tool bundled in the app: `kakimo export` writes a document as a
/// flattened PDF without opening the app.
///
/// The logic lives here, not in the tool's `main.swift`, so tests can run it without a process.
/// The export goes through ``PDFExporter``, the code behind the app's File > Export as PDF, so
/// both produce the same pages.
public enum CommandLineTool {
  /// The tool's exit statuses.
  public enum ExitStatus: Int32, Sendable {
    /// The command did what it was asked.
    case success = 0
    /// The document cannot be read or the PDF cannot be created or written.
    case failure = 1
    /// The arguments are wrong: an unknown command or option, or a missing value.
    case usage = 2
  }

  /// What `kakimo --help` prints.
  public static let help = """
    Usage: kakimo export <document.kakimo> --pdf <output.pdf>

    Writes a Kakimo document as a PDF with its annotations flattened, as the app's
    File > Export as PDF does. Hidden layers are left out.

    Options:
      --pdf <path>   Where to write the PDF. An existing file is replaced.
      -h, --help     Show this help.

    Exit status: 0 on success, 1 if the document cannot be read or the PDF cannot be
    written, 2 if the arguments are wrong.
    """

  /// The one-line reminder printed after a usage error.
  static let usageLine = "Usage: kakimo export <document.kakimo> --pdf <output.pdf>"

  /// Runs the tool.
  ///
  /// - Parameters:
  ///   - arguments: The arguments after the tool's name.
  ///   - standardOutput: Receives what goes to standard output, such as the help text.
  ///   - standardError: Receives the error messages, each ending with a newline.
  /// - Returns: The status the process exits with.
  @MainActor
  public static func run(
    _ arguments: [String], standardOutput: (String) -> Void, standardError: (String) -> Void
  ) -> ExitStatus {
    guard let command = arguments.first else {
      standardError(usageLine + "\nRun kakimo --help for details.\n")
      return .usage
    }
    if command == "-h" || command == "--help" {
      standardOutput(help + "\n")
      return .success
    }
    guard command == "export" else {
      standardError("kakimo: unknown command \(command).\n\(usageLine)\n")
      return .usage
    }
    let rest = Array(arguments.dropFirst())
    if rest.contains("-h") || rest.contains("--help") {
      standardOutput(help + "\n")
      return .success
    }
    do {
      let (input, output) = try parseExport(rest)
      try export(input, to: output)
      return .success
    } catch let error as UsageError {
      standardError("kakimo: \(error.message)\n\(usageLine)\n")
      return .usage
    } catch {
      standardError("kakimo: \(error)\n")
      return .failure
    }
  }

  /// A wrong argument; the message says which.
  private struct UsageError: Error {
    let message: String
  }

  /// A failure to read the document or write the PDF.
  struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  /// Reads the arguments of `export`.
  ///
  /// - Returns: The document's path and the PDF's path.
  /// - Throws: ``UsageError`` if an argument is unknown, repeated or missing.
  private static func parseExport(_ arguments: [String]) throws -> (String, String) {
    var input: String?
    var output: String?
    var rest = arguments[...]
    while let argument = rest.popFirst() {
      if argument == "--pdf" {
        guard output == nil else { throw UsageError(message: "--pdf is given twice.") }
        guard let value = rest.popFirst() else {
          throw UsageError(message: "--pdf needs the path of the PDF to write.")
        }
        output = value
      } else if argument.hasPrefix("-") {
        throw UsageError(message: "unknown option \(argument).")
      } else if input != nil {
        throw UsageError(message: "unexpected argument \(argument); export takes one document.")
      } else {
        input = argument
      }
    }
    guard let input else { throw UsageError(message: "the document to export is missing.") }
    guard let output else { throw UsageError(message: "--pdf <output.pdf> is missing.") }
    return (input, output)
  }

  /// Exports the document at one path to a PDF at another.
  ///
  /// - Throws: ``Failure`` if the document cannot be read or the PDF cannot be written.
  @MainActor
  private static func export(_ input: String, to output: String) throws {
    let contents: DocumentContents
    do {
      let wrapper = try FileWrapper(url: URL(fileURLWithPath: input), options: .immediate)
      contents = try DocumentContents(fileWrapper: wrapper)
    } catch let error as DocumentFormatError {
      throw Failure(description: "\(input) cannot be opened: \(reason(error)).")
    } catch {
      throw Failure(description: "\(input) cannot be read: \(error.localizedDescription)")
    }
    guard let data = PDFExporter.export(Document(contents: contents)) else {
      throw Failure(description: "the PDF could not be created.")
    }
    do {
      try data.write(to: URL(fileURLWithPath: output), options: .atomic)
    } catch {
      throw Failure(description: "\(output) cannot be written: \(error.localizedDescription)")
    }
  }

  /// Why a document cannot be opened, in words.
  static func reason(_ error: DocumentFormatError) -> String {
    switch error {
    case .notADocument:
      "it is not a Kakimo document"
    case .unsupportedVersion(let version):
      "it was saved by a later version of Kakimo (format version \(version); this tool reads "
        + "up to version \(DocumentFormat.currentVersion))"
    case .corrupted(let detail):
      "it is damaged (\(detail))"
    case .invalidAttachmentName(let name):
      "it holds an attachment with an invalid name, \(name)"
    case .notAPDF:
      "its PDF cannot be read"
    case .unencodableValue:
      "it holds a value that is not a number"
    }
  }
}
