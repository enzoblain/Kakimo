import KakimoKit
import SwiftUI

/// A sidebar listing every page as a thumbnail: click to go to a page, drag to reorder.
struct ThumbnailsSidebar: View {
  /// The document whose pages are listed, which also holds their PDF.
  let document: KakimoKit.Document
  /// The position of the current page.
  let current: Int
  /// Called when the user picks a page.
  let onSelect: (Int) -> Void
  /// Called with the page's new position after a drag moved it.
  let onMove: (Int) -> Void
  /// Called with a position to insert a new page at and show.
  let onInsert: (Int) -> Void

  /// The widest a thumbnail is drawn, in points.
  private let thumbnailWidth: CGFloat = 120
  /// Whether pages are shown inverted, so the previews match the canvas.
  @AppStorage(DisplayDefaults.nightMode) private var nightMode = false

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
          PageThumbnail(
            page: page, pdfPage: document.pdfPage(of: page), width: thumbnailWidth,
            images: document.image(named:), formulas: document.formulaPage(named:)
          )
          .modifier(NightMode(isOn: nightMode))
          Text("\(index + 1)").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .tag(page.id)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Page \(index + 1)")
        .contextMenu {
          Button("New Page Before") { onInsert(index) }
          Button("New Page After") { onInsert(index + 1) }
          Button("Duplicate Page") {
            if document.duplicatePage(at: index) != nil { onMove(index + 1) }
          }
          Divider()
          Button("Move Page Up") {
            if document.movePage(from: index, to: index - 1) { onMove(index - 1) }
          }
          .disabled(index == 0)
          Button("Move Page Down") {
            if document.movePage(from: index, to: index + 1) { onMove(index + 1) }
          }
          .disabled(index == document.pages.count - 1)
          Divider()
          Button("Delete Page") { document.deletePage(at: index) }
            .disabled(document.pages.count < 2)
        }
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

/// A small picture of one page: its paper or PDF page, highlights, pictures, formulas,
/// visible strokes and text boxes.
struct PageThumbnail: View {
  /// The page to draw. Reading its layers here makes the picture follow every edit and undo.
  let page: Page
  /// The PDF page drawn as the paper, `nil` for a page without a PDF.
  let pdfPage: CGPDFPage?
  /// The thumbnail's width, in points; the height follows the page's proportions.
  let width: CGFloat
  /// Finds the decoded picture of an attachment name.
  let images: (String) -> CGImage?
  /// Finds the cached PDF page of a formula.
  let formulas: (String) -> CGPDFPage?

  var body: some View {
    let size = page.size
    let background = page.background
    let highlights = page.highlights
    let strokes = page.visibleStrokes
    let pictures = page.images
    let formulaObjects = page.formulas
    let textBoxes = page.textBoxes
    let scale = width / size.width
    Canvas { context, _ in
      context.withCGContext { cgContext in
        cgContext.scaleBy(x: scale, y: scale)
        // Drawn like the page and its exports: the PDF replaces the paper's pattern.
        if let pdfPage {
          BackgroundRenderer.draw(.plain, size: size, in: cgContext, zoom: scale)
          PDFBackground.draw(pdfPage, size: size, in: cgContext)
        } else {
          BackgroundRenderer.draw(background, size: size, in: cgContext, zoom: scale)
        }
        HighlightRenderer.draw(highlights, in: cgContext)
        ImageRenderer.draw(pictures, source: images, in: cgContext)
        FormulaRenderer.draw(formulaObjects, source: formulas, in: cgContext)
        StrokeRenderer.draw(
          strokes, in: cgContext, whiteout: background.whiteoutColor(showsPDF: pdfPage != nil))
        TextRenderer.draw(textBoxes, in: cgContext)
      }
    }
    .frame(width: width, height: size.height * scale)
    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
  }
}
