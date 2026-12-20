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

  /// A lowercase character, or one of `upArrow`, `downArrow`, `leftArrow`, `rightArrow` and `delete`.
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
    let named = Self.namedKeys.contains(key)
    return (key.count == 1 || named) && !modifiers.isDisjoint(with: [.command, .control, .option])
  }

  /// The names of the keys with no printable character: the arrows and Delete.
  public static let namedKeys: Set<String> = [
    "upArrow", "downArrow", "leftArrow", "rightArrow", "delete",
  ]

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
    case "delete": return text + "⌫"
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
    // Look Up and Lock Screen, which macOS handles before any app.
    KeyShortcut("d", [.command, .control]), KeyShortcut("q", [.command, .control]),
  ]
}

/// A menu command whose keyboard shortcut the user can change.
public enum ShortcutCommand: String, CaseIterable, Codable, Sendable {
  /// Page menu: New Page.
  case newPage
  /// Page menu: Delete Page.
  case deletePage
  /// Page menu: Move Page Up.
  case movePageUp
  /// Page menu: Move Page Down.
  case movePageDown
  /// Layer menu: Add Layer.
  case addLayer
  /// Layer menu: Delete Layer.
  case deleteLayer
  /// Layer menu: Next Layer.
  case nextLayer
  /// Layer menu: Previous Layer.
  case previousLayer
  /// Layer menu: Merge Layer Down.
  case mergeLayerDown
  /// Layer menu: Rename Layer.
  case renameLayer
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
  /// Edit menu: Underline Selected Text.
  case underlineText
  /// Edit menu: Strike Through Selected Text.
  case strikethroughText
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
  /// Go menu: Forward.
  case forward
  /// Go menu: Next Annotated Page.
  case nextAnnotatedPage
  /// Go menu: Previous Annotated Page.
  case previousAnnotatedPage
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
  /// Go menu: Previous Page.
  case previousPage
  /// Go menu: Next Page.
  case nextPage
  /// Go menu: First Page.
  case firstPage
  /// Go menu: Last Page.
  case lastPage
  /// Go menu: Go to Page.
  case goToPage
  /// Tools menu: Pen.
  case toolPen
  /// Tools menu: Eraser.
  case toolEraser
  /// Tools menu: Stroke Eraser.
  case toolStrokeEraser
  /// Tools menu: Highlighter.
  case toolHighlighter
  /// Tools menu: Whiteout.
  case toolWhiteout
  /// Tools menu: Text.
  case toolText
  /// Tools menu: Image.
  case toolImage
  /// Tools menu: Formula.
  case toolFormula
  /// Tools menu: Select Object.
  case toolSelectObject
  /// Tools menu: Select Rectangle.
  case toolSelectRectangle
  /// Tools menu: Select Lasso.
  case toolSelectLasso
  /// Tools menu: Select Text.
  case toolSelectText
  /// Tools menu: Vertical Space.
  case toolVerticalSpace
  /// Tools menu: Hand.
  case toolHand
  /// Tools menu: Laser Pointer.
  case toolLaser
  /// Tools menu: Shape Recognition.
  case toolRecognizer
  /// Tools menu: Rectangle.
  case toolRectangle
  /// Tools menu: Ellipse.
  case toolEllipse
  /// Tools menu: Arrow.
  case toolArrow
  /// Tools menu: Double Arrow.
  case toolDoubleArrow
  /// Tools menu: Axes.
  case toolAxes
  /// Tools menu: Line.
  case toolLine
  /// Tools menu: Spline.
  case toolSpline
  /// Tools menu: Set Square.
  case toolSetSquare
  /// Tools menu: Compass.
  case toolCompass
  /// Tools menu: Default Tool.
  case defaultTool

  /// The shortcut the command has until the user changes it.
  public var defaultShortcut: KeyShortcut {
    switch self {
    case .newPage: KeyShortcut("n", [.command, .shift])
    // Xournal++'s Ctrl+Shift+Delete.
    case .deletePage: KeyShortcut("delete", [.command, .shift])
    case .movePageUp: KeyShortcut("upArrow", [.command, .option])
    case .movePageDown: KeyShortcut("downArrow", [.command, .option])
    // Xournal++'s Ctrl+L and Ctrl+Shift+L, moved to ⌥⌘ because ⌘L belongs to macOS text fields.
    case .addLayer: KeyShortcut("l", [.command, .option])
    case .deleteLayer: KeyShortcut("l", [.command, .option, .shift])
    case .nextLayer: KeyShortcut("]", [.command, .option])
    // Xournal++'s Ctrl+M and Ctrl+R; ⌥⌘M is macOS's Minimize All, hence the Shift.
    case .mergeLayerDown: KeyShortcut("m", [.command, .option, .shift])
    case .renameLayer: KeyShortcut("r", [.command, .option])
    case .previousLayer: KeyShortcut("[", [.command, .option])
    case .insertImage: KeyShortcut("i", [.command, .shift])
    case .screenshot: KeyShortcut("5", [.command, .shift, .option])
    case .editLink: KeyShortcut("k", .command)
    case .exportPDF: KeyShortcut("e", [.command, .shift])
    case .duplicate: KeyShortcut("d", .command)
    case .copyText: KeyShortcut("c", [.command, .shift])
    case .highlightText: KeyShortcut("h", [.command, .shift])
    case .underlineText: KeyShortcut("u", [.command, .shift])
    case .strikethroughText: KeyShortcut("x", [.command, .shift, .option])
    case .bringToFront: KeyShortcut("f", [.command, .shift])
    case .bringForward: KeyShortcut("f", [.command, .shift, .option])
    case .sendBackward: KeyShortcut("b", [.command, .shift, .option])
    case .sendToBack: KeyShortcut("b", [.command, .shift])
    case .back: KeyShortcut("[", .command)
    case .forward: KeyShortcut("]", .command)
    case .nextAnnotatedPage: KeyShortcut("downArrow", [.command, .control, .option])
    case .previousAnnotatedPage: KeyShortcut("upArrow", [.command, .control, .option])
    case .find: KeyShortcut("f", .command)
    case .zoomIn: KeyShortcut("+", .command)
    case .zoomOut: KeyShortcut("-", .command)
    case .actualSize: KeyShortcut("0", .command)
    case .zoomToFit: KeyShortcut("9", .command)
    // Preview's shortcut for its thumbnails sidebar.
    case .thumbnails: KeyShortcut("2", [.command, .option])
    case .nightMode: KeyShortcut("n", [.command, .option])
    case .presentation: KeyShortcut("p", [.command, .option])
    // Preview's Go to Page; ⌃⌘ arrows because ⌥⌘ arrows move pages and ⌘ arrows move the
    // insertion point in text.
    case .previousPage: KeyShortcut("upArrow", [.command, .control])
    case .nextPage: KeyShortcut("downArrow", [.command, .control])
    case .firstPage: KeyShortcut("upArrow", [.command, .control, .shift])
    case .lastPage: KeyShortcut("downArrow", [.command, .control, .shift])
    case .goToPage: KeyShortcut("g", [.command, .option])
    // Tools use ⌃⌘ and a letter, as close to Xournal++'s ⌃⇧ letters as macOS allows; the
    // shapes keep Xournal++'s digits.
    case .toolPen: KeyShortcut("p", [.command, .control])
    case .toolEraser: KeyShortcut("e", [.command, .control])
    case .toolStrokeEraser: KeyShortcut("e", [.command, .control, .shift])
    case .toolHighlighter: KeyShortcut("h", [.command, .control])
    case .toolWhiteout: KeyShortcut("w", [.command, .control])
    case .toolText: KeyShortcut("t", [.command, .control])
    case .toolImage: KeyShortcut("i", [.command, .control])
    case .toolFormula: KeyShortcut("x", [.command, .control])
    case .toolSelectObject: KeyShortcut("o", [.command, .control])
    case .toolSelectRectangle: KeyShortcut("r", [.command, .control])
    case .toolSelectLasso: KeyShortcut("g", [.command, .control])
    case .toolSelectText: KeyShortcut("y", [.command, .control])
    case .toolVerticalSpace: KeyShortcut("v", [.command, .control])
    case .toolHand: KeyShortcut("a", [.command, .control])
    case .toolLaser: KeyShortcut("p", [.command, .control, .shift])
    case .toolRecognizer: KeyShortcut("1", .command)
    case .toolRectangle: KeyShortcut("2", .command)
    case .toolEllipse: KeyShortcut("3", .command)
    case .toolArrow: KeyShortcut("4", .command)
    case .toolDoubleArrow: KeyShortcut("5", .command)
    case .toolAxes: KeyShortcut("6", .command)
    case .toolLine: KeyShortcut("7", .command)
    case .toolSpline: KeyShortcut("8", .command)
    case .toolSetSquare: KeyShortcut("u", [.command, .control])
    case .toolCompass: KeyShortcut("m", [.command, .control])
    case .defaultTool: KeyShortcut("0", [.command, .control])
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
