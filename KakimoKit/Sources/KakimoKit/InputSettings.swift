/// A button or tip, other than the primary tip or left click, that can be given a tool.
public enum InputButton: String, CaseIterable, Codable, Sendable {
  /// The first barrel button of a stylus, reported by AppKit as a right click.
  case stylusButton1
  /// The second barrel button of a stylus, reported by AppKit as a middle click.
  case stylusButton2
  /// The eraser end of a stylus.
  case eraserTip
  /// The right button of a mouse or trackpad.
  case mouseRight
  /// The middle button of a mouse.
  case mouseMiddle
  /// The fourth button of a mouse, usually "back".
  case mouse4
  /// The fifth button of a mouse, usually "forward".
  case mouse5

  /// Identifies the button an AppKit pointer event comes from.
  ///
  /// - Parameters:
  ///   - buttonNumber: The event's `buttonNumber`: 0 is the primary button, 1 the right one,
  ///     2 and above the others.
  ///   - isTablet: Whether the event comes from a tablet pen rather than a mouse or trackpad.
  ///   - isEraserEnd: Whether the pen's eraser end is the one near the tablet.
  /// - Returns: The button, or `nil` for the primary tip or left click, which use the selected
  ///   tool and cannot be remapped.
  public static func resolve(buttonNumber: Int, isTablet: Bool, isEraserEnd: Bool) -> InputButton? {
    switch buttonNumber {
    case ..<1: isTablet && isEraserEnd ? .eraserTip : nil
    case 1: isTablet ? .stylusButton1 : .mouseRight
    case 2: isTablet ? .stylusButton2 : .mouseMiddle
    case 3: isTablet ? .stylusButton2 : .mouse4
    default: isTablet ? .stylusButton2 : .mouse5
    }
  }
}

/// What a button does when it starts a gesture.
public enum ToolAssignment: String, CaseIterable, Codable, Sendable {
  /// The tool selected in the toolbar. For the eraser end, which never draws, the eraser
  /// selected in the toolbar, or the partial eraser while another tool is selected.
  case selected
  /// The pen.
  case pen
  /// The partial eraser, which cuts out the part of a stroke under the tip.
  case partialEraser
  /// The stroke eraser, which removes whole strokes.
  case strokeEraser
  /// The highlighter.
  case highlighter
  /// The whiteout, which hides ink under opaque white.
  case whiteout
  /// The laser pointer.
  case laser
  /// The rectangle selection.
  case selectRectangle
  /// The text tool.
  case text
  /// The hand, which drags the view.
  case hand
  /// Nothing: the button is ignored.
  case none
}

/// The user's input preferences: palm rejection and what each button does.
public struct InputSettings: Codable, Equatable, Sendable {
  /// Whether mouse and trackpad contact is ignored while a pen is near the tablet, so a
  /// resting palm does not draw.
  public var palmRejection: Bool
  /// The buttons the user changed; the others keep their ``defaultAssignment(for:)``.
  public var assignments: [InputButton: ToolAssignment]
  /// How many of the first drag events after a pen touches down are dropped, from 0 to 10: a
  /// workaround for tablets that report a wild first point.
  public var ignoredLeadingEvents: Int

  /// Creates settings.
  public init(
    palmRejection: Bool = true, assignments: [InputButton: ToolAssignment] = [:],
    ignoredLeadingEvents: Int = 0
  ) {
    self.palmRejection = palmRejection
    self.assignments = assignments
    self.ignoredLeadingEvents = min(max(ignoredLeadingEvents, 0), 10)
  }

  /// Decodes settings, keeping the default for any field the saved data lacks.
  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      palmRejection: try values.decodeIfPresent(Bool.self, forKey: .palmRejection) ?? true,
      assignments: try values.decodeIfPresent(
        [InputButton: ToolAssignment].self, forKey: .assignments) ?? [:],
      ignoredLeadingEvents: try values.decodeIfPresent(Int.self, forKey: .ignoredLeadingEvents)
        ?? 0)
  }

  /// What a button does until the user changes it. Flipping the stylus erases with the eraser
  /// chosen in the toolbar, as it did before buttons could be assigned.
  public static func defaultAssignment(for button: InputButton) -> ToolAssignment {
    switch button {
    case .eraserTip: .selected
    case .stylusButton1: .partialEraser
    case .mouseMiddle: .hand
    case .stylusButton2, .mouseRight, .mouse4, .mouse5: .none
    }
  }

  /// What the button does under these settings.
  public func assignment(for button: InputButton) -> ToolAssignment {
    assignments[button] ?? Self.defaultAssignment(for: button)
  }

  /// Sets what a button does; assigning its default clears the override.
  public mutating func setAssignment(_ assignment: ToolAssignment, for button: InputButton) {
    if assignment == Self.defaultAssignment(for: button) {
      assignments[button] = nil
    } else {
      assignments[button] = assignment
    }
  }

  /// Whether an event is dropped as a resting palm.
  ///
  /// - Parameters:
  ///   - isPointer: Whether the event comes from a mouse or trackpad rather than a pen.
  ///   - penIsNear: Whether a pen is in proximity of the tablet.
  /// - Returns: `true` when the event must not draw.
  public func rejects(isPointer: Bool, penIsNear: Bool) -> Bool {
    palmRejection && isPointer && penIsNear
  }
}
