import AppKit
import KakimoKit
import SwiftUI

/// What the LaTeX sheet is opened for: a new formula at a point, or an existing one to edit.
struct FormulaRequest: Identifiable {
  let id = UUID()
  /// The page the formula is on or goes on.
  let page: Page
  /// The formula being edited, `nil` for a new one.
  let formula: PageFormula?
  /// Where a new formula's top-left corner goes, in page coordinates: the click.
  let point: CGPoint
  /// The color a new formula starts with.
  let color: [Double]
}

/// What the user chose in the sheet: the source, its style and the rendering shown in the
/// preview, which the page stores so it needs no TeX to open.
struct FormulaEdit {
  var source: String
  var packages: [String]
  var color: [Double]
  var fontSize: Double
  var rendering: LaTeXRendering
}

/// The sheet that edits a formula, with a preview that follows the typing.
struct FormulaEditor: View {
  let request: FormulaRequest
  /// Called with the finished formula.
  let onDone: (FormulaEdit) -> Void
  /// Called when the user deletes the formula being edited.
  let onDelete: () -> Void
  /// Called when the user closes the sheet without keeping the change.
  let onCancel: () -> Void

  @State private var source: String
  @State private var packagesText: String
  @State private var color: Color
  @State private var fontSize: Double
  /// The last rendering and the inputs it was made from; it only counts while they match.
  @State private var rendered: (inputs: Inputs, rendering: LaTeXRendering)?
  @State private var errorMessage: String?
  @State private var isRendering = false
  @State private var preview = LaTeXPreview()

  /// Everything a rendering depends on.
  private struct Inputs: Equatable {
    var source: String
    var packages: [String]
    var color: [Double]
    var fontSize: Double
  }

  init(
    request: FormulaRequest, onDone: @escaping (FormulaEdit) -> Void,
    onDelete: @escaping () -> Void, onCancel: @escaping () -> Void
  ) {
    self.request = request
    self.onDone = onDone
    self.onDelete = onDelete
    self.onCancel = onCancel
    let formula = request.formula
    _source = State(initialValue: formula?.source ?? "")
    _packagesText = State(initialValue: formula?.packages.joined(separator: ", ") ?? "")
    _color = State(initialValue: Self.swiftUIColor(formula?.color ?? request.color))
    _fontSize = State(initialValue: formula?.fontSize ?? PageFormula.defaultFontSize)
  }

  private var packages: [String] {
    packagesText.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
  }

  private var inputs: Inputs {
    Inputs(
      source: source, packages: packages, color: Self.components(of: color), fontSize: fontSize)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Formula").font(.headline)
      TextEditor(text: $source)
        .font(.system(.body, design: .monospaced))
        .frame(height: 100)
        .border(Color(nsColor: .separatorColor))
        .accessibilityLabel("LaTeX source")
      HStack {
        TextField("Packages", text: $packagesText, prompt: Text("mathtools, cancel"))
        ColorPicker("Color", selection: $color)
        Stepper(value: $fontSize, in: 6...144, step: 2) {
          Text("Size \(Int(fontSize)) pt").monospacedDigit()
        }
      }
      previewArea
      HStack {
        if request.formula != nil {
          Button("Delete Formula", role: .destructive, action: onDelete)
        }
        Spacer()
        Button("Cancel", role: .cancel, action: onCancel)
          .keyboardShortcut(.cancelAction)
        Button(request.formula == nil ? "Insert Formula" : "Update Formula") { finish() }
          .keyboardShortcut(.return, modifiers: .command)
          .disabled(current == nil)
      }
    }
    .padding(20)
    .frame(width: 520)
    .task(id: inputs) { await render(inputs) }
  }

  /// The rendering of what is typed now, `nil` while it is out of date or failed.
  private var current: LaTeXRendering? {
    guard let rendered, rendered.inputs == inputs else { return nil }
    return rendered.rendering
  }

  @ViewBuilder private var previewArea: some View {
    VStack(alignment: .leading, spacing: 6) {
      ZStack {
        RoundedRectangle(cornerRadius: 6).fill(.white)
        if let shown = rendered?.rendering {
          FormulaPreviewCanvas(rendering: shown)
            .opacity(current == nil ? 0.4 : 1)
            .padding(8)
        }
        if isRendering { ProgressView().controlSize(.small) }
      }
      .frame(height: 120)
      .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
      .accessibilityLabel("Preview")
      if let errorMessage {
        Text(errorMessage).font(.callout).foregroundStyle(.red).fixedSize(
          horizontal: false, vertical: true)
      } else if case .mathOnly? = current?.source {
        Text("TeX is not installed: previewing with the built-in math renderer.")
          .font(.callout).foregroundStyle(.secondary)
      }
    }
  }

  private func render(_ inputs: Inputs) async {
    guard !inputs.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      rendered = nil
      errorMessage = nil
      isRendering = false
      return
    }
    isRendering = true
    do {
      let rendering = try await preview.update(
        inputs.source, fontSize: inputs.fontSize, color: inputs.color, packages: inputs.packages)
      // nil: a newer call replaced this one, which will report its own result.
      guard let rendering else { return }
      rendered = (inputs, rendering)
      errorMessage = nil
    } catch is CancellationError {
      return
    } catch {
      errorMessage = error.localizedDescription
    }
    isRendering = false
  }

  private func finish() {
    guard let rendering = current else { return }
    onDone(
      FormulaEdit(
        source: source, packages: packages, color: Self.components(of: color),
        fontSize: fontSize, rendering: rendering))
  }

  private static func swiftUIColor(_ components: [Double]) -> Color {
    let c = components + [0, 0, 0, 1].dropFirst(components.count)
    return Color(.sRGB, red: c[0], green: c[1], blue: c[2], opacity: c[3])
  }

  private static func components(of color: Color) -> [Double] {
    let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
    return [ns.redComponent, ns.greenComponent, ns.blueComponent, ns.alphaComponent].map(
      Double.init)
  }
}

/// Draws a rendering to fit its area, never larger than its own size.
private struct FormulaPreviewCanvas: View {
  let rendering: LaTeXRendering

  var body: some View {
    Canvas { context, size in
      let natural = rendering.size
      guard natural.width > 0, natural.height > 0 else { return }
      let scale = min(1, size.width / natural.width, size.height / natural.height)
      let fitted = CGSize(width: natural.width * scale, height: natural.height * scale)
      context.withCGContext { cg in
        // The canvas has its origin at the top left; the rendering draws with y up.
        cg.translateBy(x: (size.width - fitted.width) / 2, y: (size.height + fitted.height) / 2)
        cg.scaleBy(x: 1, y: -1)
        rendering.draw(in: cg, rect: CGRect(origin: .zero, size: fitted))
      }
    }
  }
}
