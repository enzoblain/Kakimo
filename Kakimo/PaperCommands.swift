import KakimoKit
import SwiftUI

/// The Page menu's paper settings: pattern, color and size of the current page.
struct PaperCommands: View {
  /// The focused window's page commands, `nil` when no document is focused.
  let actions: PageActions?

  /// A paper color offered in the menu.
  private struct PaperColor: Identifiable {
    let key: String
    var name: LocalizedStringKey { LocalizedStringKey(key) }
    let components: [Double]
    var id: String { key }
  }

  private static let colors = [
    PaperColor(key: "White", components: [1, 1, 1, 1]),
    PaperColor(key: "Cream", components: [1, 0.97, 0.84, 1]),
    PaperColor(key: "Light Yellow", components: [1, 0.99, 0.7, 1]),
    PaperColor(key: "Light Blue", components: [0.85, 0.92, 1, 1]),
    PaperColor(key: "Light Gray", components: [0.93, 0.93, 0.93, 1]),
  ]

  private static let sizes: [(name: LocalizedStringKey, size: PageSize)] = [
    ("A3", .a3), ("A4", .a4), ("A5", .a5), ("US Letter", .letter), ("US Legal", .legal),
  ]

  private static func name(of style: PageBackground.Style) -> LocalizedStringKey {
    switch style {
    case .plain: "Plain"
    case .ruled: "Ruled"
    case .ruledWithMargin: "Ruled with Margin"
    case .grid: "Grid"
    case .dots: "Dots"
    case .isometric: "Isometric Graph"
    case .isometricDots: "Isometric Dots"
    }
  }

  var body: some View {
    Picker("Paper Style", selection: paper(\.style)) {
      ForEach(PageBackground.Style.allCases, id: \.self) { Text(Self.name(of: $0)).tag($0) }
    }
    .disabled(actions == nil)
    Toggle("Show Background", isOn: shownPaper)
      .disabled(actions == nil)
    Picker("Paper Color", selection: paper(\.paperColor)) {
      ForEach(Self.colors) { Text($0.name).tag($0.components) }
    }
    .disabled(actions == nil)
    Picker("Page Size", selection: pageSize) {
      ForEach(Self.sizes, id: \.size) { Text($0.name).tag($0.size) }
    }
    .disabled(actions == nil)
    Button("Custom Paper Color…") {
      guard let actions, let color = PaperDialogs.chooseColor(current: actions.paper.paperColor)
      else { return }
      var paper = actions.paper
      paper.paperColor = color
      actions.setPaper(paper)
    }
    .disabled(actions == nil)
    Button("Custom Page Size…") {
      guard let actions, let size = PaperDialogs.chooseSize(current: actions.pageSize) else {
        return
      }
      actions.setPageSize(size)
    }
    .disabled(actions == nil)
    Button("Apply Paper to All Pages") {
      if let paper = actions?.paper { actions?.setPaperOnAllPages(paper) }
    }
    .disabled(actions == nil)
    Button("Rotate Page") { actions?.setPageSize(actions?.pageSize.rotated ?? .a4) }
      .disabled(actions == nil)
  }

  /// A binding to one paper setting of the current page.
  private func paper<Value>(_ keyPath: WritableKeyPath<PageBackground, Value>) -> Binding<Value> {
    Binding(
      get: { (actions?.paper ?? .plain)[keyPath: keyPath] },
      set: { value in
        guard var paper = actions?.paper else { return }
        paper[keyPath: keyPath] = value
        actions?.setPaper(paper)
      })
  }

  /// A binding to whether the paper, and the PDF behind it, is shown: the Background
  /// pseudo-layer's eye.
  private var shownPaper: Binding<Bool> {
    Binding(
      get: { !(actions?.paper ?? .plain).isHidden },
      set: { shown in
        guard var paper = actions?.paper else { return }
        paper.isHidden = !shown
        actions?.setPaper(paper)
      })
  }

  /// A binding to the page size, matching a preset in either orientation.
  private var pageSize: Binding<PageSize> {
    Binding(
      get: {
        let size = actions?.pageSize ?? .a4
        return Self.sizes.first { $0.size == size || $0.size.rotated == size }?.size ?? size
      },
      set: { preset in
        let landscape = (actions?.pageSize.width ?? 0) > (actions?.pageSize.height ?? 0)
        actions?.setPageSize(landscape ? preset.rotated : preset)
      })
  }
}
