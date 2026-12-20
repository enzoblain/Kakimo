import CoreGraphics
import Foundation

/// A TeX program installed on the Mac that can typeset a formula.
public struct LaTeXEngine: Hashable, Sendable {
  /// Which TeX program it is; each takes its own command line.
  public enum Kind: String, Sendable, CaseIterable {
    /// Full TeX distributions (MacTeX, BasicTeX); works offline with the installed packages.
    case pdflatex
    /// A self-contained engine that downloads the packages a document needs.
    case tectonic
  }

  /// Which program it is.
  public let kind: Kind
  /// Where the program is.
  public let executable: URL

  /// Creates an engine for a program at a known place.
  public init(kind: Kind, executable: URL) {
    self.kind = kind
    self.executable = executable
  }

  /// Where TeX distributions and Homebrew install their programs. An app opened from the Finder
  /// does not get the shell's `PATH`, so these are searched as well.
  public static let standardDirectories = [
    "/Library/TeX/texbin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/texbin",
  ].map { URL(fileURLWithPath: $0, isDirectory: true) }

  /// Finds an installed engine, `pdflatex` first because it needs no network, then
  /// `tectonic`. Returns nil when neither is installed.
  ///
  /// - Parameter directories: the folders to search, in order; by default `PATH` followed by
  ///   ``standardDirectories``.
  /// - Returns: the first engine found, or nil.
  public static func installed(in directories: [URL]? = nil) -> LaTeXEngine? {
    let directories = directories ?? searchDirectories()
    let fileManager = FileManager.default
    for kind in Kind.allCases {
      for directory in directories {
        let candidate = directory.appendingPathComponent(kind.rawValue)
        if fileManager.isExecutableFile(atPath: candidate.path) {
          return LaTeXEngine(kind: kind, executable: candidate)
        }
      }
    }
    return nil
  }

  private static func searchDirectories() -> [URL] {
    let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
    let fromPath = path.split(separator: ":").map {
      URL(fileURLWithPath: String($0), isDirectory: true)
    }
    return fromPath + standardDirectories
  }

  /// The command-line arguments that compile `file` into a PDF in `directory`, with shell
  /// escape off so a formula cannot run commands.
  func arguments(compiling file: String, into directory: URL) -> [String] {
    switch kind {
    case .pdflatex:
      [
        "-interaction=nonstopmode", "-halt-on-error", "-no-shell-escape",
        "-output-directory=\(directory.path)", file,
      ]
    case .tectonic:
      ["-X", "compile", "--untrusted", "--outdir", directory.path, file]
    }
  }
}

/// Why a formula could not be rendered. Its description is a sentence for the user.
public enum LaTeXError: Error, Equatable, Sendable, LocalizedError {
  /// The formula is empty.
  case emptyFormula
  /// A LaTeX package the formula needs is not installed.
  case missingPackage(String)
  /// TeX stopped on an error; the associated value is TeX's message.
  case compilationFailed(String)
  /// The TeX program could not be started.
  case engineFailed(String)
  /// TeX took longer than the time allowed.
  case timedOut
  /// The math-only renderer, used without TeX, does not know this command.
  case unsupportedCommand(String)
  /// The math-only renderer could not read the formula; the value says why.
  case syntax(String)

  /// The message shown to the user.
  public var errorDescription: String? {
    switch self {
    case .emptyFormula:
      localized("Type a formula to preview it.")
    case .missingPackage(let name):
      String(
        format: localized(
          "The LaTeX package “%@” is not installed. Install it with your TeX distribution (for example `tlmgr install %@`), or remove it from the formula."
        ), name, name)
    case .compilationFailed(let message):
      String(format: localized("LaTeX could not compile the formula: %@"), message)
    case .engineFailed(let reason):
      String(format: localized("LaTeX could not be started: %@"), reason)
    case .timedOut:
      localized("LaTeX took too long to compile the formula.")
    case .unsupportedCommand(let name):
      String(
        format: localized(
          "%@ needs TeX, which is not installed. Install MacTeX or tectonic to use it."),
        "\\" + name)
    case .syntax(let reason):
      String(format: localized("The formula could not be read: %@"), reason)
    }
  }

  /// Reads the error out of a TeX log: a missing package when TeX names a `.sty` file it could
  /// not find, otherwise the first error line. Returns nil when the log has no error.
  public static func parse(log: String) -> LaTeXError? {
    if let match = log.firstMatch(of: /File `([^']+)\.sty' not found/) {
      return .missingPackage(String(match.1))
    }
    guard let line = log.split(separator: "\n").first(where: { $0.hasPrefix("! ") }) else {
      return nil
    }
    var message = Substring(line)
    while message.hasPrefix("! ") { message = message.dropFirst(2) }
    if message.hasPrefix("LaTeX Error: ") { message = message.dropFirst(13) }
    while message.hasSuffix("..") { message = message.dropLast() }
    return .compilationFailed(message.trimmingCharacters(in: .whitespaces))
  }
}

/// A rendered formula: a one-page PDF and the size it is drawn at.
public struct LaTeXRendering: Hashable, Sendable {
  /// What produced it.
  public enum Source: Hashable, Sendable {
    /// An installed TeX program.
    case tex(LaTeXEngine.Kind)
    /// The built-in math-only renderer, used when TeX is not installed.
    case mathOnly
  }

  /// The formula as a one-page PDF, cropped to the formula.
  public let pdfData: Data
  /// The size it is drawn at, in points.
  public let size: CGSize
  /// What produced it.
  public let source: Source

  /// Creates a rendering from a PDF, scaled by `scale` from the PDF's own size. Returns nil
  /// when the data is not a PDF with a page.
  public init?(pdfData: Data, scale: Double = 1, source: Source) {
    guard let provider = CGDataProvider(data: pdfData as CFData),
      let page = CGPDFDocument(provider)?.page(at: 1)
    else { return nil }
    let box = page.getBoxRect(.mediaBox)
    self.pdfData = pdfData
    self.size = CGSize(width: box.width * scale, height: box.height * scale)
    self.source = source
  }

  /// Draws the formula filling `rect` in a context whose y axis points up.
  public func draw(in context: CGContext, rect: CGRect) {
    guard let provider = CGDataProvider(data: pdfData as CFData),
      let page = CGPDFDocument(provider)?.page(at: 1)
    else { return }
    let box = page.getBoxRect(.mediaBox)
    guard box.width > 0, box.height > 0 else { return }
    context.saveGState()
    context.translateBy(x: rect.minX, y: rect.minY)
    context.scaleBy(x: rect.width / box.width, y: rect.height / box.height)
    context.translateBy(x: -box.minX, y: -box.minY)
    context.drawPDFPage(page)
    context.restoreGState()
  }
}

/// Renders formulas with an installed TeX program, or with the math-only renderer when none
/// is installed.
public struct LaTeXRenderer: Sendable {
  /// The TeX program used; nil uses the math-only renderer.
  public var engine: LaTeXEngine?
  /// How long TeX may run. `tectonic` downloads packages the first time it needs them, so this
  /// is generous.
  public var timeout: Duration

  /// The size TeX typesets at, which ``render(_:fontSize:color:packages:)`` scales from.
  static let texFontSize = 10.0

  /// Creates a renderer, by default with the installed engine if there is one.
  public init(engine: LaTeXEngine? = LaTeXEngine.installed(), timeout: Duration = .seconds(120)) {
    self.engine = engine
    self.timeout = timeout
  }

  /// The LaTeX document that typesets `formula` in display math, cropped to it.
  ///
  /// - Parameters:
  ///   - formula: the math, without the surrounding `$`.
  ///   - color: red, green, blue and alpha in 0...1; alpha is ignored by TeX.
  ///   - packages: extra packages to load, such as `mathtools`.
  /// - Returns: the source of a complete LaTeX document.
  public static func document(for formula: String, color: [Double], packages: [String]) -> String {
    let rgb = (0..<3).map { index in
      String(format: "%.3f", index < color.count ? min(max(color[index], 0), 1) : 0)
    }
    let extra = packages.map { "\\usepackage{\($0)}\n" }.joined()
    return """
      \\documentclass[border=1pt]{standalone}
      \\usepackage{amsmath}
      \\usepackage{amssymb}
      \\usepackage{xcolor}
      \(extra)\\begin{document}
      \\color[rgb]{\(rgb.joined(separator: ","))}$\\displaystyle \(formula)$
      \\end{document}

      """
  }

  /// Renders `formula` at `fontSize` points.
  ///
  /// - Parameters:
  ///   - formula: the math, without the surrounding `$`.
  ///   - fontSize: the size of the formula's text, in points.
  ///   - color: red, green, blue and alpha in 0...1.
  ///   - packages: extra LaTeX packages to load; the math-only renderer ignores them.
  /// - Returns: the formula as a one-page PDF.
  /// - Throws: a ``LaTeXError`` saying what went wrong, such as a missing package.
  public func render(
    _ formula: String, fontSize: Double = 14, color: [Double] = [0, 0, 0, 1],
    packages: [String] = []
  ) async throws -> LaTeXRendering {
    let trimmed = formula.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { throw LaTeXError.emptyFormula }
    guard let engine else {
      return try MathRenderer.render(trimmed, fontSize: fontSize, color: color)
    }
    let source = Self.document(for: trimmed, color: color, packages: packages)
    let pdf = try await compile(source, with: engine)
    guard
      let rendering = LaTeXRendering(
        pdfData: pdf, scale: fontSize / Self.texFontSize, source: .tex(engine.kind))
    else { throw LaTeXError.compilationFailed("TeX produced no page.") }
    return rendering
  }

  private func compile(_ source: String, with engine: LaTeXEngine) async throws -> Data {
    let fileManager = FileManager.default
    let directory = fileManager.temporaryDirectory
      .appendingPathComponent("KakimoLaTeX-\(UUID().uuidString)", isDirectory: true)
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? fileManager.removeItem(at: directory) }

    try Data(source.utf8).write(to: directory.appendingPathComponent("formula.tex"))
    let outputURL = directory.appendingPathComponent("output.txt")
    let finished = try await run(engine, in: directory, output: outputURL)

    let output = (try? String(contentsOf: outputURL, encoding: .utf8)) ?? ""
    let log =
      (try? String(contentsOf: directory.appendingPathComponent("formula.log"), encoding: .utf8))
      ?? ""
    if !finished { throw LaTeXError.timedOut }
    if let pdf = try? Data(contentsOf: directory.appendingPathComponent("formula.pdf")),
      !pdf.isEmpty
    {
      return pdf
    }
    throw LaTeXError.parse(log: log + "\n" + output)
      ?? .compilationFailed(output.split(separator: "\n").last.map(String.init) ?? "no output.")
  }

  /// Runs the engine and waits for it; returns false when it was stopped for taking too long.
  private func run(_ engine: LaTeXEngine, in directory: URL, output: URL) async throws -> Bool {
    FileManager.default.createFile(atPath: output.path, contents: nil)
    let handle = try FileHandle(forWritingTo: output)
    defer { try? handle.close() }

    let process = Process()
    process.executableURL = engine.executable
    process.arguments = engine.arguments(compiling: "formula.tex", into: directory)
    process.currentDirectoryURL = directory
    // A file instead of a pipe: TeX can write more than a pipe buffers, and would then block.
    process.standardOutput = handle
    process.standardError = handle
    process.standardInput = FileHandle.nullDevice
    var environment = ProcessInfo.processInfo.environment
    let binDirectory = engine.executable.deletingLastPathComponent().path
    environment["PATH"] = [binDirectory, environment["PATH"] ?? "/usr/bin:/bin"].joined(
      separator: ":")
    process.environment = environment

    let timeout = timeout
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation {
        (continuation: CheckedContinuation<Bool, Error>) in
        process.terminationHandler = { process in
          continuation.resume(returning: process.terminationReason == .exit)
        }
        do {
          try process.run()
        } catch {
          process.terminationHandler = nil
          continuation.resume(throwing: LaTeXError.engineFailed(error.localizedDescription))
          return
        }
        let seconds =
          Double(timeout.components.seconds)
          + Double(timeout.components.attoseconds) / 1e18
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
          if process.isRunning { process.terminate() }
        }
      }
    } onCancel: {
      if process.isRunning { process.terminate() }
    }
  }
}

/// Renders a formula as it is typed: each call waits a moment and is dropped when a newer one
/// arrives, so TeX only runs once the typing pauses.
public actor LaTeXPreview {
  private let renderer: LaTeXRenderer
  private let delay: Duration
  private var latest = 0

  /// Creates a preview that waits `delay` after each change before rendering.
  public init(renderer: LaTeXRenderer = LaTeXRenderer(), delay: Duration = .milliseconds(300)) {
    self.renderer = renderer
    self.delay = delay
  }

  /// Renders `formula` unless a newer call arrives first.
  ///
  /// - Returns: the rendering, or nil when a newer call replaced this one.
  /// - Throws: a ``LaTeXError`` when the latest formula cannot be rendered.
  public func update(
    _ formula: String, fontSize: Double = 14, color: [Double] = [0, 0, 0, 1],
    packages: [String] = []
  ) async throws -> LaTeXRendering? {
    latest += 1
    let request = latest
    try await Task.sleep(for: delay)
    guard request == latest else { return nil }
    do {
      let rendering = try await renderer.render(
        formula, fontSize: fontSize, color: color, packages: packages)
      return request == latest ? rendering : nil
    } catch {
      // An error about a formula that has since changed would be stale.
      guard request == latest else { return nil }
      throw error
    }
  }
}
