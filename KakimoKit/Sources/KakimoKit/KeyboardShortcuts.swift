/// A key combination: a key and the modifier keys held with it.
public struct KeyShortcut: Hashable, Codable, Sendable {
  /// The modifier keys of a shortcut.
  public struct Modifiers: OptionSet, Hashable, Codable, Sendable {
    /// The bit set of the held modifiers.
    public let rawValue: UInt8

    /// Creates modifiers from their bit set.
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// The ⌘ key.
    public static let command = Modifiers(rawValue: 1)
    /// The ⇧ key.
    public static let shift = Modifiers(rawValue: 2)
    /// The ⌥ key.
    public static let option = Modifiers(rawValue: 4)
    /// The ⌃ key.
    public static let control = Modifiers(rawValue: 8)
  }

  /// A lowercase character, or one of `upArrow`, `downArrow`, `leftArrow` and `rightArrow`.
  public var key: String
  /// The modifier keys held with the key.
  public var modifiers: Modifiers

  /// Creates a shortcut; a single-character key is lowercased.
  public init(_ key: String, _ modifiers: Modifiers) {
    self.key = key.count == 1 ? key.lowercased() : key
    self.modifiers = modifiers
  }

  /// Whether the shortcut can be recorded: a known key with ⌘, ⌃ or ⌥, so typing text is never
  /// taken over.
  public var isValid: Bool {
    let named = Self.arrowKeys.contains(key)
    return (key.count == 1 || named) && !modifiers.isDisjoint(with: [.command, .control, .option])
  }

  /// The names of the arrow keys, which have no printable character.
  public static let arrowKeys: Set<String> = ["upArrow", "downArrow", "leftArrow", "rightArrow"]

  /// The shortcut as menus print it, such as `⇧⌘N`.
  public var display: String {
    var text = ""
    if modifiers.contains(.control) { text += "⌃" }
    if modifiers.contains(.option) { text += "⌥" }
    if modifiers.contains(.shift) { text += "⇧" }
    if modifiers.contains(.command) { text += "⌘" }
    switch key {
    case "upArrow": return text + "↑"
    case "downArrow": return text + "↓"
    case "leftArrow": return text + "←"
    case "rightArrow": return text + "→"
    default: return text + key.uppercased()
    }
  }

  /// Shortcuts macOS or the standard menus already use, which cannot be reassigned.
  public static let reserved: Set<KeyShortcut> = [
    KeyShortcut("c", .command), KeyShortcut("v", .command), KeyShortcut("x", .command),
    KeyShortcut("a", .command), KeyShortcut("z", .command), KeyShortcut("z", [.command, .shift]),
    KeyShortcut("s", .command), KeyShortcut("s", [.command, .shift]),
    KeyShortcut("n", .command), KeyShortcut("o", .command), KeyShortcut("w", .command),
    KeyShortcut("q", .command), KeyShortcut("m", .command), KeyShortcut("h", .command),
    KeyShortcut(",", .command), KeyShortcut("g", .command), KeyShortcut("g", [.command, .shift]),
    // Print and Page Setup, the Find submenu's selection shortcuts, full screen, and window keys.
    KeyShortcut("p", .command), KeyShortcut("p", [.command, .shift]),
    KeyShortcut("e", .command), KeyShortcut("j", .command),
    KeyShortcut("f", [.command, .control]), KeyShortcut("w", [.command, .option]),
    KeyShortcut("m", [.command, .option]), KeyShortcut("h", [.command, .option]),
    KeyShortcut("`", .command), KeyShortcut("/", [.command, .shift]),
  ]
}

/// A menu command whose keyboard shortcut the user can change.
public enum ShortcutCommand: String, CaseIterable, Codable, Sendable {
  /// Page menu: New Page.
  case newPage
  /// Page menu: Move Page Up.
  case movePageUp
  /// Page menu: Move Page Down.
  case movePageDown
  /// File menu: Insert Image.
  case insertImage
  /// File menu: Screenshot of Area.
  case screenshot
  /// Edit menu: Link.
  case editLink
  /// File menu: Export as PDF.
  case exportPDF
  /// Edit menu: Duplicate.
  case duplicate
  /// Edit menu: Copy Selected Text.
  case copyText
  /// Edit menu: Highlight Selected Text.
  case highlightText
  /// Arrange menu: Bring to Front.
  case bringToFront
  /// Arrange menu: Bring Forward.
  case bringForward
  /// Arrange menu: Send Backward.
  case sendBackward
  /// Arrange menu: Send to Back.
  case sendToBack
  /// Go menu: Back.
  case back
  /// Edit menu: Find in PDF.
  case find
  /// View menu: Zoom In.
  case zoomIn
  /// View menu: Zoom Out.
  case zoomOut
  /// View menu: Actual Size.
  case actualSize
  /// View menu: Zoom to Fit.
  case zoomToFit
  /// View menu: Thumbnails.
  case thumbnails
  /// View menu: Night Mode.
  case nightMode
  /// View menu: Start or End Presentation.
  case presentation

  /// The shortcut the command has until the user changes it.
  public var defaultShortcut: KeyShortcut {
    switch self {
    case .newPage: KeyShortcut("n", [.command, .shift])
    case .movePageUp: KeyShortcut("upArrow", [.command, .option])
    case .movePageDown: KeyShortcut("downArrow", [.command, .option])
    case .insertImage: KeyShortcut("i", [.command, .shift])
    case .screenshot: KeyShortcut("5", [.command, .shift, .option])
    case .editLink: KeyShortcut("k", .command)
    case .exportPDF: KeyShortcut("e", [.command, .shift])
    case .duplicate: KeyShortcut("d", .command)
    case .copyText: KeyShortcut("c", [.command, .shift])
    case .highlightText: KeyShortcut("h", [.command, .shift])
    case .bringToFront: KeyShortcut("f", [.command, .shift])
    case .bringForward: KeyShortcut("f", [.command, .shift, .option])
    case .sendBackward: KeyShortcut("b", [.command, .shift, .option])
    case .sendToBack: KeyShortcut("b", [.command, .shift])
    case .back: KeyShortcut("[", .command)
    case .find: KeyShortcut("f", .command)
    case .zoomIn: KeyShortcut("+", .command)
    case .zoomOut: KeyShortcut("-", .command)
    case .actualSize: KeyShortcut("0", .command)
    case .zoomToFit: KeyShortcut("9", .command)
    // Preview's shortcut for its thumbnails sidebar.
    case .thumbnails: KeyShortcut("2", [.command, .option])
    case .nightMode: KeyShortcut("n", [.command, .option])
    case .presentation: KeyShortcut("p", [.command, .option])
    }
  }
}

/// Why a shortcut could not be assigned.
public enum ShortcutError: Error, Equatable, Sendable {
  /// The combination is not a valid shortcut.
  case invalid
  /// macOS or a standard menu already uses the combination.
  case reserved
  /// Another command already has the combination.
  case conflict(ShortcutCommand)
}

/// The shortcut of every command: the defaults plus the user's changes.
public struct ShortcutMap: Codable, Equatable, Sendable {
  private var changed: [ShortcutCommand: KeyShortcut] = [:]
  private var removed: Set<ShortcutCommand> = []

  /// Creates a map where every command has its default shortcut.
  public init() {}

  /// The shortcut of a command, `nil` when the user removed it.
  public func shortcut(for command: ShortcutCommand) -> KeyShortcut? {
    if removed.contains(command) { return nil }
    return changed[command] ?? command.defaultShortcut
  }

  /// The command that uses a shortcut, other than `command` itself.
  public func owner(of shortcut: KeyShortcut, excluding command: ShortcutCommand? = nil)
    -> ShortcutCommand?
  {
    ShortcutCommand.allCases.first { $0 != command && self.shortcut(for: $0) == shortcut }
  }

  /// Gives a command a shortcut, refusing combinations that are invalid, reserved or taken.
  public mutating func set(_ shortcut: KeyShortcut, for command: ShortcutCommand) throws {
    guard shortcut.isValid else { throw ShortcutError.invalid }
    guard !KeyShortcut.reserved.contains(shortcut) else { throw ShortcutError.reserved }
    if let other = owner(of: shortcut, excluding: command) { throw ShortcutError.conflict(other) }
    removed.remove(command)
    changed[command] = shortcut == command.defaultShortcut ? nil : shortcut
  }

  /// Leaves a command without a shortcut.
  public mutating func remove(_ command: ShortcutCommand) {
    changed[command] = nil
    removed.insert(command)
  }

  /// Restores a command's default shortcut when no other command has taken it meanwhile.
  public mutating func reset(_ command: ShortcutCommand) throws {
    try set(command.defaultShortcut, for: command)
  }

  /// Whether a command differs from its default.
  public func isCustomized(_ command: ShortcutCommand) -> Bool {
    shortcut(for: command) != command.defaultShortcut
  }

  /// Restores every default.
  public mutating func resetAll() { self = ShortcutMap() }
}
