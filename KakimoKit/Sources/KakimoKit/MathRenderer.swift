import CoreGraphics
import CoreText
import Foundation

/// Typesets the common subset of TeX math without TeX: letters, numbers, operators, Greek
/// letters and symbols, superscripts and subscripts, fractions, roots, large operators,
/// function names and text. It is used when no TeX program is installed, and throws
/// ``LaTeXError/unsupportedCommand(_:)`` for anything beyond that subset.
enum MathRenderer {
  /// Renders `formula` at `fontSize` points as a one-page PDF cropped to it.
  static func render(_ formula: String, fontSize: Double, color: [Double]) throws
    -> LaTeXRendering
  {
    var parser = MathParser(formula)
    let nodes = try parser.parseAll()
    let cgColor = CGColor(
      srgbRed: color.count > 0 ? color[0] : 0, green: color.count > 1 ? color[1] : 0,
      blue: color.count > 2 ? color[2] : 0, alpha: color.count > 3 ? color[3] : 1)
    let layout = MathLayout(baseSize: fontSize, color: cgColor)
    let box = layout.row(nodes, style: .display)

    let padding = fontSize * 0.1
    var mediaBox = CGRect(
      x: 0, y: 0, width: max(box.width, 1) + 2 * padding,
      height: max(box.ascent + box.descent, 1) + 2 * padding)
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
      let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
    else { throw LaTeXError.syntax(localized("the formula could not be drawn.")) }
    context.beginPDFPage(nil)
    box.draw(context, CGPoint(x: padding, y: padding + box.descent))
    context.endPDFPage()
    context.closePDF()
    guard let rendering = LaTeXRendering(pdfData: data as Data, source: .mathOnly) else {
      throw LaTeXError.syntax(localized("the formula could not be drawn."))
    }
    return rendering
  }
}

// MARK: - Parsing

/// A piece of a formula.
indirect enum MathNode: Equatable {
  /// How a symbol is set and spaced.
  enum Kind: Equatable {
    /// A variable, set in italic.
    case variable
    /// A number, letter or symbol set upright with no extra space.
    case ordinary
    /// A binary operator such as + or ×, with medium space around it.
    case binary
    /// A relation such as = or ≤, with wider space around it.
    case relation
    /// Punctuation such as a comma, with a thin space after it.
    case punctuation
  }

  case symbol(String, Kind)
  /// A sum, product, integral or limit; `limits` puts the scripts above and below.
  case largeOperator(String, limits: Bool, upright: Bool)
  case group([MathNode])
  case scripts(base: MathNode, upperScript: MathNode?, lowerScript: MathNode?)
  case fraction(MathNode, MathNode)
  case root(MathNode, index: MathNode?)
  case text(String, bold: Bool)
  /// Horizontal space, in ems.
  case space(Double)
}

/// Reads a formula into ``MathNode``s.
struct MathParser {
  private let characters: [Character]
  private var index = 0

  init(_ formula: String) {
    characters = Array(formula)
  }

  /// Parses the whole formula.
  mutating func parseAll() throws -> [MathNode] {
    let nodes = try parseRow(until: nil)
    return nodes
  }

  private mutating func parseRow(until closing: Character?) throws -> [MathNode] {
    var nodes: [MathNode] = []
    while true {
      skipWhitespace()
      guard index < characters.count else {
        if closing != nil { throw LaTeXError.syntax(localized("a { is not closed.")) }
        return nodes
      }
      let character = characters[index]
      if character == closing {
        index += 1
        return nodes
      }
      if character == "}" { throw LaTeXError.syntax(localized("a } has no matching {.")) }
      if character == "^" || character == "_" {
        index += 1
        let script = try parseArgument()
        let base = nodes.popLast() ?? .group([])
        nodes.append(try attach(script, upperScript: character == "^", to: base))
        continue
      }
      if character == "'" {
        index += 1
        let base = nodes.popLast() ?? .group([])
        nodes.append(try attach(.symbol("′", .ordinary), upperScript: true, to: base))
        continue
      }
      nodes.append(try parseAtom())
    }
  }

  private func attach(_ script: MathNode, upperScript: Bool, to base: MathNode) throws
    -> MathNode
  {
    if case .scripts(let inner, let sup, let sub) = base {
      if upperScript, sup == nil {
        return .scripts(base: inner, upperScript: script, lowerScript: sub)
      }
      if !upperScript, sub == nil {
        return .scripts(base: inner, upperScript: sup, lowerScript: script)
      }
      throw LaTeXError.syntax(
        localized(upperScript ? "a symbol has two superscripts." : "a symbol has two subscripts."))
    }
    return .scripts(
      base: base, upperScript: upperScript ? script : nil, lowerScript: upperScript ? nil : script)
  }

  /// One symbol, command or braced group: the argument of `^`, `_` or a command.
  private mutating func parseArgument() throws -> MathNode {
    skipWhitespace()
    guard index < characters.count else {
      throw LaTeXError.syntax(localized("an argument is missing."))
    }
    if characters[index] == "{" {
      index += 1
      return .group(try parseRow(until: "}"))
    }
    return try parseAtom()
  }

  private mutating func parseAtom() throws -> MathNode {
    let character = characters[index]
    index += 1
    switch character {
    case "{":
      return .group(try parseRow(until: "}"))
    case "\\":
      return try parseCommand()
    case "+", "*":
      return .symbol(character == "*" ? "∗" : "+", .binary)
    case "-":
      return .symbol("−", .binary)
    case "=", "<", ">":
      return .symbol(String(character), .relation)
    case ",", ";":
      return .symbol(String(character), .punctuation)
    case "&", "#", "%", "$", "~":
      throw LaTeXError.syntax(
        String(format: localized("“%@” cannot be used here."), String(character)))
    default:
      return .symbol(String(character), character.isLetter ? .variable : .ordinary)
    }
  }

  private mutating func parseCommand() throws -> MathNode {
    guard index < characters.count else {
      throw LaTeXError.syntax(localized("a \\ ends the formula."))
    }
    var name = ""
    while index < characters.count, characters[index].isLetter, characters[index].isASCII {
      name.append(characters[index])
      index += 1
    }
    if name.isEmpty {
      let symbol = characters[index]
      index += 1
      switch symbol {
      case ",": return .space(3.0 / 18)
      case ":", ">": return .space(4.0 / 18)
      case ";": return .space(5.0 / 18)
      case "!": return .space(-3.0 / 18)
      case " ": return .space(6.0 / 18)
      case "{", "}", "|", "%", "$", "&", "#", "_":
        return .symbol(String(symbol), .ordinary)
      default: throw LaTeXError.unsupportedCommand(String(symbol))
      }
    }
    if let symbol = MathSymbols.symbols[name] { return .symbol(symbol.0, symbol.1) }
    if let large = MathSymbols.largeOperators[name] {
      return .largeOperator(large.0, limits: large.1, upright: false)
    }
    if MathSymbols.functions.contains(name) {
      return .largeOperator(
        name, limits: MathSymbols.functionsWithLimits.contains(name), upright: true)
    }
    switch name {
    case "frac", "dfrac", "tfrac":
      let numerator = try parseArgument()
      return .fraction(numerator, try parseArgument())
    case "sqrt":
      skipWhitespace()
      var rootIndex: MathNode?
      if index < characters.count, characters[index] == "[" {
        index += 1
        rootIndex = .group(try parseRow(until: "]"))
      }
      return .root(try parseArgument(), index: rootIndex)
    case "text", "textrm", "mathrm", "operatorname", "mathbf", "textbf":
      return .text(try readRawGroup(), bold: name.hasSuffix("bf"))
    case "left", "right", "big", "Big", "bigl", "bigr", "Bigl", "Bigr":
      // Delimiters are not stretched without TeX; the delimiter itself is kept.
      skipWhitespace()
      guard index < characters.count else {
        throw LaTeXError.syntax(
          String(format: localized("%@ needs a delimiter."), "\\" + name))
      }
      if characters[index] == "." {
        index += 1
        return .group([])
      }
      return try parseAtom()
    case "quad": return .space(1)
    case "qquad": return .space(2)
    case "displaystyle", "textstyle": return .group([])
    default: throw LaTeXError.unsupportedCommand(name)
    }
  }

  /// The text of a braced argument, as typed.
  private mutating func readRawGroup() throws -> String {
    skipWhitespace()
    guard index < characters.count, characters[index] == "{" else {
      throw LaTeXError.syntax(localized("text must be in braces."))
    }
    index += 1
    var depth = 1
    var text = ""
    while index < characters.count {
      let character = characters[index]
      index += 1
      if character == "{" { depth += 1 }
      if character == "}" {
        depth -= 1
        if depth == 0 { return text }
      }
      text.append(character)
    }
    throw LaTeXError.syntax(localized("a { is not closed."))
  }

  private mutating func skipWhitespace() {
    while index < characters.count, characters[index].isWhitespace { index += 1 }
  }
}

/// The commands the math-only renderer knows.
enum MathSymbols {
  static let symbols: [String: (String, MathNode.Kind)] = {
    var table: [String: (String, MathNode.Kind)] = [:]
    let greek: [(String, String)] = [
      ("alpha", "α"), ("beta", "β"), ("gamma", "γ"), ("delta", "δ"), ("epsilon", "ϵ"),
      ("varepsilon", "ε"), ("zeta", "ζ"), ("eta", "η"), ("theta", "θ"), ("vartheta", "ϑ"),
      ("iota", "ι"), ("kappa", "κ"), ("lambda", "λ"), ("mu", "μ"), ("nu", "ν"), ("xi", "ξ"),
      ("pi", "π"), ("varpi", "ϖ"), ("rho", "ρ"), ("varrho", "ϱ"), ("sigma", "σ"),
      ("varsigma", "ς"), ("tau", "τ"), ("upsilon", "υ"), ("phi", "ϕ"), ("varphi", "φ"),
      ("chi", "χ"), ("psi", "ψ"), ("omega", "ω"),
    ]
    for (name, symbol) in greek { table[name] = (symbol, .variable) }
    let capitals: [(String, String)] = [
      ("Gamma", "Γ"), ("Delta", "Δ"), ("Theta", "Θ"), ("Lambda", "Λ"), ("Xi", "Ξ"), ("Pi", "Π"),
      ("Sigma", "Σ"), ("Upsilon", "Υ"), ("Phi", "Φ"), ("Psi", "Ψ"), ("Omega", "Ω"),
    ]
    for (name, symbol) in capitals { table[name] = (symbol, .ordinary) }
    let binary: [(String, String)] = [
      ("pm", "±"), ("mp", "∓"), ("times", "×"), ("div", "÷"), ("cdot", "⋅"), ("ast", "∗"),
      ("circ", "∘"), ("cup", "∪"), ("cap", "∩"), ("wedge", "∧"), ("land", "∧"), ("vee", "∨"),
      ("lor", "∨"), ("setminus", "∖"), ("oplus", "⊕"), ("otimes", "⊗"),
    ]
    for (name, symbol) in binary { table[name] = (symbol, .binary) }
    let relations: [(String, String)] = [
      ("leq", "≤"), ("le", "≤"), ("geq", "≥"), ("ge", "≥"), ("neq", "≠"), ("ne", "≠"),
      ("approx", "≈"), ("equiv", "≡"), ("sim", "∼"), ("simeq", "≃"), ("cong", "≅"),
      ("propto", "∝"), ("ll", "≪"), ("gg", "≫"), ("in", "∈"), ("notin", "∉"), ("ni", "∋"),
      ("subset", "⊂"), ("subseteq", "⊆"), ("supset", "⊃"), ("supseteq", "⊇"), ("to", "→"),
      ("rightarrow", "→"), ("leftarrow", "←"), ("gets", "←"), ("leftrightarrow", "↔"),
      ("Rightarrow", "⇒"), ("Leftarrow", "⇐"), ("Leftrightarrow", "⇔"), ("implies", "⟹"),
      ("iff", "⟺"), ("mapsto", "↦"), ("mid", "∣"), ("parallel", "∥"), ("perp", "⊥"),
    ]
    for (name, symbol) in relations { table[name] = (symbol, .relation) }
    let ordinary: [(String, String)] = [
      ("infty", "∞"), ("partial", "∂"), ("nabla", "∇"), ("forall", "∀"), ("exists", "∃"),
      ("emptyset", "∅"), ("varnothing", "∅"), ("neg", "¬"), ("lnot", "¬"), ("ldots", "…"),
      ("dots", "…"), ("cdots", "⋯"), ("vdots", "⋮"), ("ddots", "⋱"), ("prime", "′"),
      ("angle", "∠"), ("triangle", "△"), ("hbar", "ℏ"), ("ell", "ℓ"), ("Re", "ℜ"),
      ("Im", "ℑ"), ("aleph", "ℵ"), ("langle", "⟨"), ("rangle", "⟩"), ("lfloor", "⌊"),
      ("rfloor", "⌋"), ("lceil", "⌈"), ("rceil", "⌉"), ("vert", "|"), ("Vert", "‖"),
      ("lbrace", "{"), ("rbrace", "}"), ("degree", "°"), ("checkmark", "✓"),
    ]
    for (name, symbol) in ordinary { table[name] = (symbol, .ordinary) }
    return table
  }()

  /// Large operators, with whether display style puts their scripts above and below.
  static let largeOperators: [String: (String, Bool)] = [
    "sum": ("∑", true), "prod": ("∏", true), "coprod": ("∐", true), "int": ("∫", false),
    "iint": ("∬", false), "iiint": ("∭", false), "oint": ("∮", false),
    "bigcup": ("⋃", true), "bigcap": ("⋂", true), "bigoplus": ("⨁", true),
    "bigotimes": ("⨂", true),
  ]

  /// Function names set upright.
  static let functions: Set<String> = [
    "sin", "cos", "tan", "cot", "sec", "csc", "arcsin", "arccos", "arctan", "sinh", "cosh",
    "tanh", "log", "ln", "lg", "exp", "lim", "liminf", "limsup", "max", "min", "sup", "inf",
    "det", "dim", "ker", "deg", "gcd", "arg", "Pr",
  ]

  /// Function names whose scripts go below in display style, like `\lim_{x \to 0}`.
  static let functionsWithLimits: Set<String> = [
    "lim", "liminf", "limsup", "max", "min", "sup", "inf", "det", "gcd", "Pr",
  ]
}

// MARK: - Layout

/// A laid-out piece of a formula: its extent around the baseline and how to draw it with its
/// baseline's left end at a point, in a context whose y axis points up.
struct MathBox {
  var width: Double
  var ascent: Double
  var descent: Double
  var draw: (CGContext, CGPoint) -> Void
}

/// Lays out ``MathNode``s with sizes and spacing close to TeX's.
struct MathLayout {
  /// TeX's styles, which set the size of scripts and fraction parts.
  enum Style {
    case display, text, script, scriptScript

    var scale: Double {
      switch self {
      case .display, .text: 1
      case .script: 0.7
      case .scriptScript: 0.5
      }
    }

    var script: Style {
      switch self {
      case .display, .text: .script
      case .script, .scriptScript: .scriptScript
      }
    }

    var fractionPart: Style {
      switch self {
      case .display: .text
      case .text: .script
      case .script, .scriptScript: .scriptScript
      }
    }
  }

  let baseSize: Double
  let color: CGColor

  func row(_ nodes: [MathNode], style: Style) -> MathBox {
    var boxes: [MathBox] = []
    let size = baseSize * style.scale
    let spaced = style == .display || style == .text
    var previous: MathNode.Kind?
    for node in nodes {
      var kind: MathNode.Kind?
      if case .symbol(_, let symbolKind) = node { kind = symbolKind }
      // A binary operator that starts a row or follows another operator is a sign: no space.
      if kind == .binary, previous == nil || previous == .binary || previous == .relation {
        kind = .ordinary
      }
      let gap: Double
      switch kind {
      case .binary: gap = 4.0 / 18
      case .relation: gap = 5.0 / 18
      default: gap = 0
      }
      if spaced, gap > 0 { boxes.append(space(gap * size)) }
      boxes.append(box(node, style: style))
      if spaced, gap > 0 { boxes.append(space(gap * size)) }
      if spaced, kind == .punctuation { boxes.append(space(3.0 / 18 * size)) }
      // A function name such as sin is followed by a thin space, as in TeX.
      if case .largeOperator(_, _, true) = node { boxes.append(space(3.0 / 18 * size)) }
      if case .scripts(.largeOperator(_, _, true), _, _) = node {
        boxes.append(space(3.0 / 18 * size))
      }
      previous = kind ?? .ordinary
    }
    return horizontal(boxes)
  }

  private func box(_ node: MathNode, style: Style) -> MathBox {
    let size = baseSize * style.scale
    switch node {
    case .symbol(let text, let kind):
      return glyphs(text, size: size, italic: kind == .variable && text.count == 1)
    case .largeOperator(let text, _, let upright):
      if upright { return glyphs(text, size: size, italic: false) }
      return glyphs(text, size: size * (style == .display ? 1.6 : 1.2), italic: false)
    case .group(let nodes):
      return row(nodes, style: style)
    case .text(let text, let bold):
      return glyphs(text, size: size, italic: false, bold: bold)
    case .space(let ems):
      return space(ems * size)
    case .scripts(let base, let upperScript, let lowerScript):
      return scripts(base: base, upperScript: upperScript, lowerScript: lowerScript, style: style)
    case .fraction(let numerator, let denominator):
      return fraction(numerator, denominator, style: style)
    case .root(let radicand, let index):
      return root(radicand, index: index, style: style)
    }
  }

  private func space(_ width: Double) -> MathBox {
    MathBox(width: width, ascent: 0, descent: 0) { _, _ in }
  }

  private func glyphs(_ text: String, size: Double, italic: Bool, bold: Bool = false) -> MathBox {
    let name = bold ? "STIXGeneral-Bold" : italic ? "STIXGeneral-Italic" : "STIXGeneral-Regular"
    let font = CTFontCreateWithName(name as CFString, size, nil)
    let string = NSAttributedString(
      string: text,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
      ])
    let line = CTLineCreateWithAttributedString(string)
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
    // Use the ink, not the font's line height, so scripts and fractions sit snugly.
    let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    let inkAscent = ink.isEmpty ? Double(ascent) * 0.7 : max(Double(ink.maxY), 0)
    let inkDescent = ink.isEmpty ? 0 : max(Double(-ink.minY), 0)
    return MathBox(width: width, ascent: inkAscent, descent: inkDescent) { context, origin in
      context.textPosition = origin
      CTLineDraw(line, context)
    }
  }

  private func horizontal(_ boxes: [MathBox]) -> MathBox {
    let width = boxes.reduce(0) { $0 + $1.width }
    let ascent = boxes.map(\.ascent).max() ?? 0
    let descent = boxes.map(\.descent).max() ?? 0
    return MathBox(width: width, ascent: ascent, descent: descent) { context, origin in
      var x = origin.x
      for box in boxes {
        box.draw(context, CGPoint(x: x, y: origin.y))
        x += box.width
      }
    }
  }

  private func scripts(base: MathNode, upperScript: MathNode?, lowerScript: MathNode?, style: Style)
    -> MathBox
  {
    let size = baseSize * style.scale
    let baseBox = box(base, style: style)
    let up = upperScript.map { box($0, style: style.script) }
    let down = lowerScript.map { box($0, style: style.script) }

    if case .largeOperator(_, true, _) = base, style == .display {
      return limits(baseBox, above: up, below: down, gap: size * 0.15)
    }

    let raise = max(size * 0.4, baseBox.ascent - (up?.ascent ?? 0) * 0.6)
    let lower = max(
      size * (up == nil ? 0.15 : 0.25), baseBox.descent + (down?.ascent ?? 0) * 0.5 - size * 0.1)
    let scriptWidth = max(up?.width ?? 0, down?.width ?? 0)
    let ascent = max(baseBox.ascent, up.map { raise + $0.ascent } ?? 0)
    let descent = max(baseBox.descent, down.map { lower + $0.descent } ?? 0)
    // An integral sign slants, so its scripts sit further right to clear it.
    var kern = size * 0.05
    if case .largeOperator(_, false, false) = base { kern = size * 0.2 }
    return MathBox(width: baseBox.width + kern + scriptWidth, ascent: ascent, descent: descent) {
      context, origin in
      baseBox.draw(context, origin)
      let x = origin.x + baseBox.width + kern
      up?.draw(context, CGPoint(x: x, y: origin.y + raise))
      down?.draw(context, CGPoint(x: x, y: origin.y - lower))
    }
  }

  private func limits(_ base: MathBox, above: MathBox?, below: MathBox?, gap: Double) -> MathBox {
    let width = max(base.width, above?.width ?? 0, below?.width ?? 0)
    let ascent = base.ascent + (above.map { gap + $0.descent + $0.ascent } ?? 0)
    let descent = base.descent + (below.map { gap + $0.ascent + $0.descent } ?? 0)
    return MathBox(width: width, ascent: ascent, descent: descent) { context, origin in
      base.draw(context, CGPoint(x: origin.x + (width - base.width) / 2, y: origin.y))
      if let above {
        let y = origin.y + base.ascent + gap + above.descent
        above.draw(context, CGPoint(x: origin.x + (width - above.width) / 2, y: y))
      }
      if let below {
        let y = origin.y - base.descent - gap - below.ascent
        below.draw(context, CGPoint(x: origin.x + (width - below.width) / 2, y: y))
      }
    }
  }

  private func fraction(_ numerator: MathNode, _ denominator: MathNode, style: Style) -> MathBox {
    let size = baseSize * style.scale
    let top = box(numerator, style: style.fractionPart)
    let bottom = box(denominator, style: style.fractionPart)
    let axis = size * 0.25
    let rule = max(size * 0.05, 0.5)
    let gap = size * 0.15
    let padding = size * 0.1
    let width = max(top.width, bottom.width) + 2 * padding
    let ascent = axis + rule / 2 + gap + top.descent + top.ascent
    let descent = max(bottom.ascent + bottom.descent + gap + rule / 2 - axis, 0)
    let color = color
    return MathBox(width: width, ascent: ascent, descent: descent) { context, origin in
      let barY = origin.y + axis
      context.setFillColor(color)
      context.fill(
        CGRect(x: origin.x + padding / 2, y: barY - rule / 2, width: width - padding, height: rule))
      top.draw(
        context,
        CGPoint(x: origin.x + (width - top.width) / 2, y: barY + rule / 2 + gap + top.descent))
      bottom.draw(
        context,
        CGPoint(x: origin.x + (width - bottom.width) / 2, y: barY - rule / 2 - gap - bottom.ascent))
    }
  }

  private func root(_ radicand: MathNode, index: MathNode?, style: Style) -> MathBox {
    let size = baseSize * style.scale
    let inner = box(radicand, style: style)
    let rule = max(size * 0.05, 0.5)
    let gap = size * 0.12
    let signWidth = size * 0.55
    let top = max(inner.ascent, size * 0.5) + gap
    let bottom = max(inner.descent, size * 0.05)
    let indexBox = index.map { box($0, style: .scriptScript) }
    let indexShift = max((indexBox?.width ?? 0) - signWidth * 0.5, 0)
    let ascent = max(top + rule, indexBox.map { top * 0.6 + $0.ascent + $0.descent } ?? 0)
    let width = indexShift + signWidth + inner.width + size * 0.1
    let color = color
    return MathBox(width: width, ascent: ascent, descent: bottom) { context, origin in
      let x = origin.x + indexShift
      let path = CGMutablePath()
      path.move(to: CGPoint(x: x, y: origin.y + top * 0.35))
      path.addLine(to: CGPoint(x: x + signWidth * 0.25, y: origin.y + top * 0.45))
      path.addLine(to: CGPoint(x: x + signWidth * 0.5, y: origin.y - bottom))
      path.addLine(to: CGPoint(x: x + signWidth, y: origin.y + top + rule / 2))
      path.addLine(
        to: CGPoint(x: x + signWidth + inner.width + size * 0.1, y: origin.y + top + rule / 2))
      context.saveGState()
      context.setStrokeColor(color)
      context.setLineWidth(rule)
      context.setLineJoin(.round)
      context.addPath(path)
      context.strokePath()
      context.restoreGState()
      inner.draw(context, CGPoint(x: x + signWidth, y: origin.y))
      if let indexBox {
        indexBox.draw(
          context, CGPoint(x: origin.x, y: origin.y + top * 0.6 + indexBox.descent))
      }
    }
  }
}
