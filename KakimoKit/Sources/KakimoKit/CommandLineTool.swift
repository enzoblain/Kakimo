import Foundation

/// The `kakimo` command-line tool bundled in the app: `kakimo export` writes a document as a
/// flattened PDF, or as PNG or SVG images, without opening the app.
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
    Usage: kakimo export <document.kakimo> [--pdf <file.pdf>] [--png <folder>] [--svg <folder>]
                         [options]

    Writes a Kakimo document as a PDF with its annotations flattened, or as one image per page,
    as the app's File > Export commands do. Hidden layers are left out. At least one of --pdf,
    --png and --svg is needed; they can be combined.

    Outputs:
      --pdf <path>      Where to write the PDF. An existing file is replaced.
      --png <folder>    Write one PNG per page into the folder, which is created if needed.
      --svg <folder>    Write one SVG per page into the folder, which is created if needed.

    Options:
      --range <pages>   Only these pages, such as 1-3,5 or 7-. Default: every page.
      --png-dpi <n>     PNG resolution in dots per inch, 1 to 2400. Default: 144.
      --no-background   Leave out the paper and the PDF behind the pages.
      --no-ruling       Keep the paper color and the PDF, but not the ruled, grid or dotted
                        pattern.
      --layers-progressively
                        Write each page once per layer, each time with one more layer: pages of
                        a PDF, or files "Page N - K name" for images.
      --layers-alone    Write one image per layer holding that layer's strokes alone.
                        Images only.
      -h, --help        Show this help.

    Exit status: 0 on success, 1 if the document cannot be read or an output cannot be
    written, 2 if the arguments are wrong.
    """

  /// The one-line reminder printed after a usage error.
  static let usageLine =
    "Usage: kakimo export <document.kakimo> [--pdf <file.pdf>] [--png <folder>] [--svg <folder>]"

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
      let request = try parseExport(rest)
      try export(request)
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

  /// A failure to read the document or write an output.
  struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  /// What `export` was asked to do.
  private struct ExportRequest {
    var input = ""
    var pdf: String?
    var png: String?
    var svg: String?
    var range: String?
    var dpi: Double?
    var background = ExportBackground.all
    var progressive = false
    var layersAlone = false
  }

  /// Reads the arguments of `export`.
  ///
  /// - Throws: ``UsageError`` if an argument is unknown, repeated or missing.
  private static func parseExport(_ arguments: [String]) throws -> ExportRequest {
    var request = ExportRequest()
    var input: String?
    var rest = arguments[...]
    func value(of option: String, _ what: String) throws -> String {
      guard let value = rest.popFirst() else {
        throw UsageError(message: "\(option) needs \(what).")
      }
      return value
    }
    func once(_ current: String?, _ option: String) throws {
      if current != nil { throw UsageError(message: "\(option) is given twice.") }
    }
    while let argument = rest.popFirst() {
      switch argument {
      case "--pdf":
        try once(request.pdf, argument)
        request.pdf = try value(of: argument, "the path of the PDF to write")
      case "--png":
        try once(request.png, argument)
        request.png = try value(of: argument, "the folder to write the PNG files into")
      case "--svg":
        try once(request.svg, argument)
        request.svg = try value(of: argument, "the folder to write the SVG files into")
      case "--range":
        try once(request.range, argument)
        request.range = try value(of: argument, "the pages to export, such as 1-3,5")
      case "--png-dpi":
        let text = try value(of: argument, "a resolution in dots per inch")
        guard let dpi = Double(text), dpi >= 1, dpi <= 2400 else {
          throw UsageError(message: "--png-dpi needs a number from 1 to 2400, not \(text).")
        }
        request.dpi = dpi
      case "--no-background":
        request.background = .none
      case "--no-ruling":
        if request.background == .all { request.background = .noRuling }
      case "--layers-progressively":
        request.progressive = true
      case "--layers-alone":
        request.layersAlone = true
      default:
        if argument.hasPrefix("-") {
          throw UsageError(message: "unknown option \(argument).")
        } else if input != nil {
          throw UsageError(
            message: "unexpected argument \(argument); export takes one document.")
        }
        input = argument
      }
    }
    guard let input else { throw UsageError(message: "the document to export is missing.") }
    request.input = input
    guard request.pdf != nil || request.png != nil || request.svg != nil else {
      throw UsageError(message: "--pdf <output.pdf>, --png <folder> or --svg <folder> is missing.")
    }
    return request
  }

  /// Exports the document of a request.
  ///
  /// - Throws: ``Failure`` if the document cannot be read, the page range is wrong or an output
  ///   cannot be written.
  @MainActor
  private static func export(_ request: ExportRequest) throws {
    let input = request.input
    let contents: DocumentContents
    do {
      let wrapper = try FileWrapper(url: URL(fileURLWithPath: input), options: .immediate)
      contents = try DocumentContents(fileWrapper: wrapper)
    } catch let error as DocumentFormatError {
      throw Failure(description: "\(input) cannot be opened: \(reason(error)).")
    } catch {
      throw Failure(description: "\(input) cannot be read: \(error.localizedDescription)")
    }
    let document = Document(contents: contents)
    var options = ExportOptions(
      background: request.background, dpi: request.dpi ?? ExportOptions.defaultDPI,
      progressiveLayers: request.progressive)
    if let range = request.range {
      guard let pages = ExportOptions.parsePageRange(range, count: document.pages.count) else {
        throw Failure(
          description:
            "the page range \(range) is not valid for a document of \(document.pages.count) pages."
        )
      }
      options.pages = pages
    }
    if let output = request.pdf {
      guard let data = PDFExporter.export(document, options: options) else {
        throw Failure(description: "the PDF could not be created.")
      }
      try write(data, to: URL(fileURLWithPath: output))
    }
    for (folder, format) in [(request.png, ImageFormat.png), (request.svg, .svg)] {
      guard let folder else { continue }
      guard
        let files = ImageExporter.images(
          of: document, format: format, options: options, layersAlone: request.layersAlone)
      else {
        throw Failure(description: "the \(format.fileExtension) images could not be created.")
      }
      let url = URL(fileURLWithPath: folder, isDirectory: true)
      do {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
      } catch {
        throw Failure(description: "\(folder) cannot be created: \(error.localizedDescription)")
      }
      for file in files { try write(file.data, to: url.appendingPathComponent(file.name)) }
    }
  }

  private static func write(_ data: Data, to url: URL) throws {
    do {
      try data.write(to: url, options: .atomic)
    } catch {
      throw Failure(description: "\(url.path) cannot be written: \(error.localizedDescription)")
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
