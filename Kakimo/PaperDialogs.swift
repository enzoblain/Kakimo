import AppKit
import KakimoKit

/// The dialogs that ask for a free paper color and a free page size.
@MainActor
enum PaperDialogs {
  /// Asks for a paper color.
  ///
  /// - Parameters:
  ///   - current: The page's color as red, green, blue and alpha.
  ///   - completion: Called with the chosen color, unless the user cancels.
  static func chooseColor(
    current: [Double], then completion: @escaping @MainActor ([Double]) -> Void
  ) {
    let well = NSColorWell(frame: NSRect(x: 0, y: 0, width: 80, height: 28))
    well.color = NSColor(
      srgbRed: current[0], green: current[1], blue: current[2], alpha: 1)
    let alert = NSAlert()
    alert.messageText = String(localized: "Paper Color")
    alert.informativeText = String(localized: "Click the color to choose any paper color.")
    alert.accessoryView = well
    alert.addButton(withTitle: String(localized: "Set Color"))
    alert.addButton(withTitle: String(localized: "Cancel"))
    alert.present { response in
      NSColorPanel.shared.close()
      guard response == .alertFirstButtonReturn, let rgb = well.color.usingColorSpace(.sRGB)
      else { return }
      completion([
        Double(rgb.redComponent), Double(rgb.greenComponent), Double(rgb.blueComponent), 1,
      ])
    }
  }

  /// Asks for a page width and height in a chosen unit.
  ///
  /// - Parameters:
  ///   - current: The page's size, shown in millimetres to start with.
  ///   - completion: Called with the chosen size, unless the user cancels or the values are not
  ///     a valid size.
  static func chooseSize(
    current: PageSize, then completion: @escaping @MainActor (PageSize) -> Void
  ) {
    let unit = NSPopUpButton(frame: .zero, pullsDown: false)
    let units = PageSize.Unit.allCases
    unit.addItems(withTitles: [
      String(localized: "Millimetres"), String(localized: "Centimetres"),
      String(localized: "Inches"), String(localized: "Points"),
    ])
    let width = NSTextField(string: String(format: "%.1f", current.width / units[0].pointsPerUnit))
    let height = NSTextField(
      string: String(format: "%.1f", current.height / units[0].pointsPerUnit))
    for field in [width, height] {
      field.widthAnchor.constraint(equalToConstant: 90).isActive = true
    }
    var shownUnit = 0
    unit.target = nil
    let converter = UnitChange {
      let newIndex = unit.indexOfSelectedItem
      for field in [width, height] {
        let points = field.doubleValue * units[shownUnit].pointsPerUnit
        field.stringValue = String(format: "%.2f", points / units[newIndex].pointsPerUnit)
      }
      shownUnit = newIndex
    }
    unit.target = converter
    unit.action = #selector(UnitChange.changed)
    let stack = NSStackView(views: [
      row(String(localized: "Width"), width), row(String(localized: "Height"), height),
      row(String(localized: "Unit"), unit),
    ])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.frame = NSRect(x: 0, y: 0, width: 220, height: 90)
    let alert = NSAlert()
    alert.messageText = String(localized: "Custom Page Size")
    alert.accessoryView = stack
    alert.addButton(withTitle: String(localized: "Set Size"))
    alert.addButton(withTitle: String(localized: "Cancel"))
    // The popup holds its target weakly: keep the converter alive until the result is read.
    alert.present { response in
      withExtendedLifetime(converter) {
        guard response == .alertFirstButtonReturn,
          let size = PageSize(
            width: width.doubleValue, height: height.doubleValue,
            unit: units[unit.indexOfSelectedItem])
        else { return }
        completion(size)
      }
    }
  }

  private static func row(_ title: String, _ control: NSView) -> NSStackView {
    let label = NSTextField(labelWithString: title)
    label.widthAnchor.constraint(equalToConstant: 60).isActive = true
    return NSStackView(views: [label, control])
  }

  /// Receives the unit popup's action.
  private final class UnitChange: NSObject {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func changed() { handler() }
  }
}
