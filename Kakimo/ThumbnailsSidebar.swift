import KakimoKit
import SwiftUI

/// A sidebar listing every page as a thumbnail: click to go to a page, drag to reorder.
struct ThumbnailsSidebar: View {
  /// The document whose pages are listed.
  let document: KakimoKit.Document
  /// The position of the current page.
  let current: Int
  /// Called when the user picks a page.
  let onSelect: (Int) -> Void
  /// Called with the page's new position after a drag moved it.
  let onMove: (Int) -> Void

  /// The widest a thumbnail is drawn, in points.
  private let thumbnailWidth: CGFloat = 120

  var body: some View {
    List(
      selection: Binding(
        get: { document.pages[current].id },
        set: { id in
          if let index = document.pages.firstIndex(where: { $0.id == id }) { onSelect(index) }
        })
    ) {
      ForEach(Array(document.pages.enumerated()), id: \.element.id) { index, page in
        VStack(spacing: 4) {
          PageThumbnail(page: page, width: thumbnailWidth)
          Text("\(index + 1)").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .tag(page.id)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Page \(index + 1)")
      }
      .onMove { source, destination in
        guard let from = source.first else { return }
        // `onMove` gives the insertion point before removal; the model wants the final index.
        let to = destination > from ? destination - 1 : destination
        if document.movePage(from: from, to: to) { onMove(to) }
      }
    }
    .frame(width: 160)
  }
}

/// A small picture of one page: its paper and the strokes of its visible layers.
struct PageThumbnail: View {
  /// The page to draw. Reading its layers here makes the picture follow every edit and undo.
  let page: Page
  /// The thumbnail's width, in points; the height follows the page's proportions.
  let width: CGFloat

  var body: some View {
    let size = page.size
    let background = page.background
    let strokes = page.visibleStrokes
    let scale = width / size.width
    Canvas { context, _ in
      context.withCGContext { cgContext in
        cgContext.scaleBy(x: scale, y: scale)
        BackgroundRenderer.draw(background, size: size, in: cgContext, zoom: scale)
        StrokeRenderer.draw(strokes, pen: Pen(), in: cgContext)
      }
    }
    .frame(width: width, height: size.height * scale)
    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
  }
}
