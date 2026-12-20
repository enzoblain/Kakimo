import Foundation

/// A control of the window toolbar that the user can show, hide and reorder.
public enum ToolbarControl: String, CaseIterable, Codable, Sendable {
  /// The page thumbnails sidebar toggle.
  case thumbnails
  /// The segmented picker of drawing tools, erasers, text and the hand.
  case tools
  /// The menu of shapes and the spline.
  case shapes
  /// The menu of selection tools.
  case selection
  /// The vertical space toggle.
  case verticalSpace
  /// The menu of geometry instruments and snapping.
  case geometry
  /// The style popover button.
  case style
  /// A few colors from the palette, applied to the selected tool and the selection.
  case colors
  /// Three widths, fine, medium and thick, applied to the selected tool and the selection.
  case widths
  /// The button that goes back to the default pen.
  case defaultTool
  /// The outline and search sidebar toggle, shown only for documents with a PDF.
  case sidebar
  /// The layers panel toggle.
  case layers
  /// The menu of page layouts: single column, pairs, horizontal strip or columns.
  case pageLayout
  /// The night mode toggle, which inverts the pages on screen.
  case nightMode
  /// The button that starts the presentation.
  case presentation
}

/// Where the floating toolbox sits in a window, as fractions of the free space.
///
/// Fractions rather than points, so the toolbox stays inside the window when it is resized.
public struct ToolboxPlacement: Codable, Equatable, Sendable {
  /// Horizontal position, from 0 (left edge) to 1 (right edge).
  public var x: Double
  /// Vertical position, from 0 (top edge) to 1 (bottom edge).
  public var y: Double

  /// Creates a placement, clamping both fractions to 0...1.
  public init(x: Double, y: Double) {
    self.x = min(max(x, 0), 1)
    self.y = min(max(y, 0), 1)
  }

  /// Where the toolbox starts: near the top left corner.
  public static let `default` = ToolboxPlacement(x: 0.02, y: 0.05)

  /// The top left corner of a toolbox of `size` that sits at this placement in `container`.
  public func origin(
    of size: (width: Double, height: Double), in container: (width: Double, height: Double)
  ) -> (x: Double, y: Double) {
    (
      x: max(container.width - size.width, 0) * x,
      y: max(container.height - size.height, 0) * y
    )
  }

  /// The placement of a toolbox of `size` whose top left corner is at `origin` in `container`.
  public static func placement(
    origin: (x: Double, y: Double), size: (width: Double, height: Double),
    in container: (width: Double, height: Double)
  ) -> ToolboxPlacement {
    let freeWidth = container.width - size.width
    let freeHeight = container.height - size.height
    return ToolboxPlacement(
      x: freeWidth > 0 ? origin.x / freeWidth : 0,
      y: freeHeight > 0 ? origin.y / freeHeight : 0)
  }
}

/// Which toolbar controls are shown and in what order, and whether and where the toolbox floats.
public struct ToolbarLayout: Codable, Equatable, Sendable {
  /// The shown controls, in display order, each at most once.
  public var controls: [ToolbarControl]
  /// Whether the floating toolbox is shown.
  public var showsToolbox: Bool
  /// Where the floating toolbox sits.
  public var toolboxPlacement: ToolboxPlacement

  /// Creates a layout, dropping repeated controls.
  public init(
    controls: [ToolbarControl] = ToolbarControl.allCases, showsToolbox: Bool = false,
    toolboxPlacement: ToolboxPlacement = .default
  ) {
    var seen = Set<ToolbarControl>()
    self.controls = controls.filter { seen.insert($0).inserted }
    self.showsToolbox = showsToolbox
    self.toolboxPlacement = toolboxPlacement
  }

  /// The controls that are not shown, in their default order.
  public var hiddenControls: [ToolbarControl] {
    ToolbarControl.allCases.filter { !controls.contains($0) }
  }

  /// Shows or hides a control; a control shown again goes to the end.
  public mutating func setShown(_ control: ToolbarControl, _ shown: Bool) {
    if shown {
      if !controls.contains(control) { controls.append(control) }
    } else {
      controls.removeAll { $0 == control }
    }
  }

  /// Moves the controls at `offsets` before position `destination`, as a SwiftUI list does.
  public mutating func move(from offsets: IndexSet, to destination: Int) {
    let moved = offsets.map { controls[$0] }
    let before = offsets.filter { $0 < destination }.count
    for offset in offsets.reversed() { controls.remove(at: offset) }
    controls.insert(contentsOf: moved, at: destination - before)
  }

  /// Back to the default toolbar; the toolbox keeps its visibility and place.
  public mutating func resetControls() {
    controls = ToolbarControl.allCases
  }

  /// Adds the controls a layout neither shows nor hides, those an update brought, each after
  /// the nearest control that precedes it in the default order (first if none is shown).
  ///
  /// - Parameters:
  ///   - controls: The shown controls, in display order.
  ///   - hidden: The controls the user hid.
  /// - Returns: The controls with the new ones added.
  static func addingNewControls(
    to controls: [ToolbarControl], hidden: Set<ToolbarControl>
  ) -> [ToolbarControl] {
    var result = controls
    let all = ToolbarControl.allCases
    for (position, control) in all.enumerated()
    where !result.contains(control) && !hidden.contains(control) {
      let before = all[..<position].reversed().lazy.compactMap { result.firstIndex(of: $0) }.first
      result.insert(control, at: before.map { $0 + 1 } ?? 0)
    }
    return result
  }

  private enum CodingKeys: String, CodingKey {
    case controls, hidden, showsToolbox, toolboxPlacement
  }

  /// Reads a layout, ignoring controls a later version removed and showing the controls added
  /// since it was saved, which are neither in its shown nor in its hidden list.
  ///
  /// A layout saved before the hidden list was written has none: every control it does not
  /// show counts as new and is shown.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    // Decoding each name apart so one unknown control does not discard the whole layout.
    func controls(_ key: CodingKeys) throws -> [ToolbarControl]? {
      try container.decodeIfPresent([String].self, forKey: key)?
        .compactMap(ToolbarControl.init(rawValue:))
    }
    let shown = try controls(.controls) ?? ToolbarControl.allCases
    let hidden = Set(try controls(.hidden) ?? [])
    self.init(
      controls: Self.addingNewControls(to: shown, hidden: hidden),
      showsToolbox: try container.decodeIfPresent(Bool.self, forKey: .showsToolbox) ?? false,
      toolboxPlacement: try container.decodeIfPresent(
        ToolboxPlacement.self, forKey: .toolboxPlacement) ?? .default)
  }

  /// Writes the layout with the controls it hides, so a control added later can be told apart
  /// from one the user hid.
  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(controls, forKey: .controls)
    try container.encode(hiddenControls, forKey: .hidden)
    try container.encode(showsToolbox, forKey: .showsToolbox)
    try container.encode(toolboxPlacement, forKey: .toolboxPlacement)
  }
}
