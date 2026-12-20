import CoreGraphics
import Foundation
import Testing

@testable import KakimoKit

struct LaTeXTests {
  private let mathOnly = LaTeXRenderer(engine: nil)

  @Test func mathOnlyRendersAFormulaWithoutTeX() async throws {
    let rendering = try await mathOnly.render(
      #"x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}"#, fontSize: 14)
    #expect(rendering.source == .mathOnly)
    #expect(rendering.size.width > 60)
    // A fraction stacks two lines, so it is taller than one line of text.
    #expect(rendering.size.height > 14 * 1.5)
    let document = CGPDFDocument(CGDataProvider(data: rendering.pdfData as CFData)!)
    #expect(document?.numberOfPages == 1)
  }

  @Test func mathOnlyScalesWithTheFontSize() async throws {
    let small = try await mathOnly.render(#"\sum_{i=1}^{n} i^2"#, fontSize: 10)
    let large = try await mathOnly.render(#"\sum_{i=1}^{n} i^2"#, fontSize: 30)
    #expect(large.size.width > small.size.width * 2.5)
    #expect(large.size.height > small.size.height * 2.5)
  }

  @Test func mathOnlyDrawsInk() async throws {
    let rendering = try await mathOnly.render(
      #"\alpha + \beta"#, fontSize: 20, color: [1, 0, 0, 1])
    let width = Int(rendering.size.width.rounded(.up))
    let height = Int(rendering.size.height.rounded(.up))
    let context = try #require(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    rendering.draw(in: context, rect: CGRect(origin: .zero, size: rendering.size))
    let pixels = try #require(context.data).bindMemory(to: UInt8.self, capacity: width * height * 4)
    let red = (0..<(width * height)).filter { pixels[$0 * 4] > 128 && pixels[$0 * 4 + 3] > 128 }
    #expect(red.count > 20)
  }

  @Test(arguments: [
    #"\lim_{x \to 0} \frac{\sin x}{x} = 1"#, #"\int_0^\infty e^{-x^2} dx"#,
    #"\sqrt[3]{x} \leq \left( \frac{a}{b} \right)"#, #"f'(x) \neq \text{const}"#,
    #"\Gamma(n) \cdot \mathbf{v}_{i,j}"#,
  ])
  func mathOnlyRendersCommonFormulas(_ formula: String) async throws {
    let rendering = try await mathOnly.render(formula)
    #expect(rendering.size.width > 0)
  }

  @Test func mathOnlyNamesACommandItDoesNotKnow() async {
    await #expect(throws: LaTeXError.unsupportedCommand("mathfrak")) {
      try await mathOnly.render(#"\mathfrak{g}"#)
    }
    let message = LaTeXError.unsupportedCommand("mathfrak").localizedDescription
    #expect(message.contains("\\mathfrak") && message.contains("TeX"))
  }

  @Test func mathOnlyReportsUnbalancedBraces() async {
    await #expect(throws: LaTeXError.syntax("a { is not closed.")) {
      try await mathOnly.render(#"\frac{a}{b"#)
    }
    await #expect(throws: LaTeXError.syntax("a } has no matching {.")) {
      try await mathOnly.render("a}")
    }
  }

  @Test func emptyFormulaAsksForInput() async {
    await #expect(throws: LaTeXError.emptyFormula) { try await mathOnly.render("  \n") }
  }

  @Test func parsesAMissingPackageFromEitherEngine() {
    let pdflatex = """
      (/usr/local/texlive/2025/texmf-dist/tex/latex/amsmath/amsmath.sty)
      ! LaTeX Error: File `tikz-cd.sty' not found.

      Type X to quit or <RETURN> to proceed,
      """
    let tectonic = """
      (amstext.sty (amsgen.sty)) (amsbsy.sty) (amsopn.sty))
      ! ! LaTeX Error: File `nosuchpkg.sty' not found..
      \\@missingfileerror ...or: File `#1.#2' not found.}
      """
    #expect(LaTeXError.parse(log: pdflatex) == .missingPackage("tikz-cd"))
    #expect(LaTeXError.parse(log: tectonic) == .missingPackage("nosuchpkg"))
    let message = LaTeXError.missingPackage("tikz-cd").localizedDescription
    #expect(message.contains("“tikz-cd” is not installed"))
  }

  @Test func parsesTheFirstErrorLine() {
    let log = "(formula.aux)\n! Undefined control sequence.\nl.6 \\foo\n! Emergency stop."
    #expect(LaTeXError.parse(log: log) == .compilationFailed("Undefined control sequence."))
    #expect(LaTeXError.parse(log: "Output written on formula.pdf") == nil)
  }

  @Test func documentWrapsTheFormulaInDisplayMath() {
    let source = LaTeXRenderer.document(for: "x^2", color: [1, 0, 0.5, 1], packages: ["mathtools"])
    #expect(source.contains(#"\documentclass[border=1pt]{standalone}"#))
    #expect(source.contains(#"\usepackage{mathtools}"#))
    #expect(source.contains(#"\color[rgb]{1.000,0.000,0.500}$\displaystyle x^2$"#))
  }

  @Test func findsAnEngineInTheGivenFolders() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("KakimoEngine-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(LaTeXEngine.installed(in: [folder]) == nil)

    let tectonic = folder.appendingPathComponent("tectonic")
    FileManager.default.createFile(
      atPath: tectonic.path, contents: Data("#!/bin/sh\n".utf8),
      attributes: [.posixPermissions: 0o755])
    #expect(
      LaTeXEngine.installed(in: [folder]) == LaTeXEngine(kind: .tectonic, executable: tectonic))

    let pdflatex = folder.appendingPathComponent("pdflatex")
    FileManager.default.createFile(
      atPath: pdflatex.path, contents: Data("#!/bin/sh\n".utf8),
      attributes: [.posixPermissions: 0o755])
    #expect(LaTeXEngine.installed(in: [folder])?.kind == .pdflatex)
  }

  @Test func reportsAnEngineThatCannotStart() async {
    let missing = LaTeXEngine(
      kind: .pdflatex, executable: URL(fileURLWithPath: "/nonexistent/pdflatex"))
    await #expect {
      try await LaTeXRenderer(engine: missing).render("x")
    } throws: { error in
      if case .engineFailed = error as? LaTeXError { return true }
      return false
    }
  }

  @Test func previewDropsSupersededFormulas() async throws {
    let preview = LaTeXPreview(renderer: mathOnly, delay: .milliseconds(50))
    async let first = preview.update(#"\frac{a}{"#)
    try await Task.sleep(for: .milliseconds(10))
    async let second = preview.update(#"\frac{a}{b}"#)
    // The first formula is incomplete, but it was replaced, so its error is not reported.
    let (old, new) = try await (first, second)
    #expect(old == nil)
    #expect(new?.source == .mathOnly)
  }

  // Runs only on Macs with TeX; tectonic may download packages on its first run.
  @Test(.enabled(if: LaTeXEngine.installed() != nil), .timeLimit(.minutes(5)))
  func texRendersAFormulaAndNamesAMissingPackage() async throws {
    let renderer = LaTeXRenderer()
    let rendering = try await renderer.render(#"\int_0^1 x^2\,dx = \frac{1}{3}"#, fontSize: 20)
    #expect(rendering.source == .tex(try #require(renderer.engine).kind))
    #expect(rendering.size.width > 40 && rendering.size.height > 20)

    await #expect(throws: LaTeXError.missingPackage("kakimo-no-such-package")) {
      try await renderer.render("x", packages: ["kakimo-no-such-package"])
    }
  }
}
