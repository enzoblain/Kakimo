import Foundation
import Testing

/// Checks the app's string catalog against the app's sources, so no menu, button or label is
/// left in English in the French interface.
///
/// The app's own tests run sandboxed and cannot read the sources; these run from the package.
struct AppLocalizationTests {
  /// The repository's root, three folders above this file.
  private let root = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()

  /// The keys of the catalog that have a French translation, and those that do not.
  private func catalog() throws -> (translated: Set<String>, untranslated: [String]) {
    let url = root.appending(path: "Kakimo/Localizable.xcstrings")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    let strings = try #require((json as? [String: Any])?["strings"] as? [String: Any])
    var translated: Set<String> = []
    var untranslated: [String] = []
    for (key, entry) in strings {
      let entry = entry as? [String: Any] ?? [:]
      let french = (entry["localizations"] as? [String: Any])?["fr"] as? [String: Any]
      let unit = french?["stringUnit"] as? [String: Any]
      if entry["shouldTranslate"] as? Bool == false || unit?["state"] as? String == "translated"
        || french?["variations"] != nil
      {
        translated.insert(key)
      } else {
        untranslated.append(key)
      }
    }
    return (translated, untranslated)
  }

  @Test func everyCatalogEntryHasAFrenchTranslation() throws {
    let untranslated = try catalog().untranslated
    #expect(untranslated.isEmpty, "No French translation for \(untranslated.sorted())")
  }

  @Test func everyLiteralOfTheInterfaceIsInTheCatalog() throws {
    let translated = try catalog().translated
    let folder = root.appending(path: "Kakimo")
    let sources = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: nil
    ).filter { $0.pathExtension == "swift" }
    try #require(!sources.isEmpty)
    for source in sources {
      let text = try String(contentsOf: source, encoding: .utf8)
      // An empty label, such as a color well's, has nothing to translate.
      for literal in try Self.localizedLiterals(in: text) where !literal.isEmpty {
        let pattern = try Regex(Self.keyPattern(for: literal))
        #expect(
          translated.contains { $0.wholeMatch(of: pattern) != nil },
          "\(source.lastPathComponent): “\(literal)” has no French translation")
      }
    }
  }

  @Test func everyStringThePackageLooksUpIsInTheCatalog() throws {
    let translated = try catalog().translated
    let folder = root.appending(path: "KakimoKit/Sources/KakimoKit")
    let sources = try #require(
      FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
    ).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    try #require(!sources.isEmpty)
    for source in sources {
      let text = try String(contentsOf: source, encoding: .utf8)
      for literal in try Self.localizedLiterals(in: text, calls: Self.packageLookups) {
        let pattern = try Regex(Self.keyPattern(for: literal))
        #expect(
          translated.contains { $0.wholeMatch(of: pattern) != nil },
          "\(source.lastPathComponent): “\(literal)” has no French translation")
      }
    }
  }

  @Test func literalsAreFoundWithTheirInterpolations() throws {
    let code = #"""
      Button("Append PDF Pages…") { append() }
      Text("Page \(current + 1) of \(count(of: "pages"))")
      Text(verbatim: "Kakimo")
      .help("Hide \(Text(control.title))")
      """#
    #expect(
      try Self.localizedLiterals(in: code) == [
        "Append PDF Pages…", #"Page \(current + 1) of \(count(of: "pages"))"#,
        #"Hide \(Text(control.title))"#,
      ])
    let pattern = try Regex(Self.keyPattern(for: #"Page \(a) of \(b)"#))
    #expect("Page %lld of %lld".wholeMatch(of: pattern) != nil)
  }

  /// The calls whose first string literal SwiftUI looks up in the catalog.
  private static let localizingCalls =
    #"(?:(?:\b(?:Text|Button|Toggle|Label|Menu|Picker|Section|CommandMenu|LabeledContent|TextField|Stepper|ColorPicker|LocalizedStringKey|LocalizedStringResource)|\.(?:help|accessibilityLabel|accessibilityHint|navigationTitle))\(|String\(localized:)\s*$"#

  /// The package's lookups in the app's catalog: `localized(_:)`, and the undo names and
  /// color names it passes to them.
  private static let packageLookups = #"(?:\blocalized\(|\bactionName:\s*|\bname:\s*)$"#

  /// The string literals passed first to a call that localizes them, as written in the source,
  /// interpolations included.
  static func localizedLiterals(
    in text: String, calls: String = localizingCalls
  ) throws -> [String] {
    let characters = Array(text)
    let call = try Regex(calls)
    var literals: [String] = []
    var index = 0
    while index < characters.count {
      guard characters[index] == "\"" else {
        index += 1
        continue
      }
      // A multi-line literal is never a label: skip it whole.
      if index + 2 < characters.count, characters[index + 1] == "\"",
        characters[index + 2] == "\""
      {
        index = skipMultiline(characters, from: index + 3)
        continue
      }
      let end = endOfLiteral(characters, from: index + 1)
      let before = String(characters[max(0, index - 80)..<index])
      if before.firstMatch(of: call) != nil {
        literals.append(String(characters[(index + 1)..<end]))
      }
      index = end + 1
    }
    return literals
  }

  /// The position of the quote closing a literal whose content starts at `start`.
  private static func endOfLiteral(_ characters: [Character], from start: Int) -> Int {
    var index = start
    while index < characters.count {
      switch characters[index] {
      case "\\":
        if index + 1 < characters.count, characters[index + 1] == "(" {
          index = endOfInterpolation(characters, from: index + 2) + 1
        } else {
          index += 2
        }
      case "\"":
        return index
      default:
        index += 1
      }
    }
    return index
  }

  /// The position of the parenthesis closing an interpolation whose content starts at `start`.
  private static func endOfInterpolation(_ characters: [Character], from start: Int) -> Int {
    var depth = 1
    var index = start
    while index < characters.count {
      switch characters[index] {
      case "(": depth += 1
      case ")":
        depth -= 1
        if depth == 0 { return index }
      case "\"":
        index = endOfLiteral(characters, from: index + 1)
      default: break
      }
      index += 1
    }
    return index
  }

  /// The position just past the `"""` closing a multi-line literal.
  private static func skipMultiline(_ characters: [Character], from start: Int) -> Int {
    var index = start
    while index + 2 < characters.count {
      if characters[index] == "\"", characters[index + 1] == "\"", characters[index + 2] == "\"" {
        return index + 3
      }
      index += 1
    }
    return characters.count
  }

  /// A pattern matching the catalog key of a literal: each interpolation becomes a format
  /// specifier, whose type the source does not say.
  static func keyPattern(for literal: String) -> String {
    let characters = Array(literal)
    var pattern = ""
    var index = 0
    while index < characters.count {
      let character = characters[index]
      if character == "\\", index + 1 < characters.count {
        let next = characters[index + 1]
        if next == "(" {
          pattern += #"%(?:\d+\$)?(?:lld|ld|d|llu|lu|u|@|lf|f)"#
          index = endOfInterpolation(characters, from: index + 2) + 1
          continue
        }
        let escaped: Character =
          switch next {
          case "n": "\n"
          case "t": "\t"
          default: next
          }
        pattern += NSRegularExpression.escapedPattern(for: String(escaped))
        index += 2
        continue
      }
      // A literal percent sign is written %% in a key that has specifiers, % otherwise.
      pattern +=
        character == "%" ? "%%?" : NSRegularExpression.escapedPattern(for: String(character))
      index += 1
    }
    return pattern
  }
}
