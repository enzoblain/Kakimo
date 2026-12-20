import CoreGraphics
import Foundation
import PDFKit

/// An entry of a PDF's outline, with the document page it leads to.
public struct PDFOutlineItem: Identifiable, Hashable, Sendable {
  /// A unique identity, for lists.
  public let id = UUID()
  /// The entry's label.
  public var title: String
  /// The index in ``Document/pages`` the entry leads to, or `nil` if it has no destination
  /// among the document's pages.
  public var page: Int?
  /// The entries nested under this one, `nil` for a leaf.
  public var children: [PDFOutlineItem]?
}

/// Where a link of a PDF page leads.
public enum PDFLinkTarget: Hashable, Sendable {
  /// Another page of the document, by its index in ``Document/pages``.
  case page(Int)
  /// A web address or other URL.
  case url(URL)
}

/// A clickable link of a PDF page.
public struct PDFLink: Hashable, Sendable {
  /// The link's area, in the page's coordinates (points, origin at the top left).
  public var rect: CGRect
  /// Where the link leads.
  public var target: PDFLinkTarget
}

/// A page where a search found the text.
public struct PDFSearchHit: Identifiable, Hashable, Sendable {
  /// A unique identity, for lists.
  public let id = UUID()
  /// The index in ``Document/pages`` of the page the text is on.
  public var page: Int
  /// The matched text's lines, in the page's coordinates (points, origin at the top left).
  public var rects: [CGRect]
  /// The text around the match, for a result list.
  public var context: String
}

/// Reads the outline, the links and the text of the PDF a document shows, and answers in the
/// document's own page numbers and coordinates, so the pages' order and the PDF's can differ.
///
/// This is the PDFKit bridge: PDFKit knows destinations and text, the document knows which of
/// its pages shows which PDF page.
@MainActor
public final class PDFNavigator {
  private let document: Document
  private let attachment: String
  private let source: PDFDocument

  /// Creates a navigator over the PDF attached to a document.
  ///
  /// - Parameter document: The document.
  ///   The initializer fails if no page of the document shows a readable PDF.
  public init?(document: Document) {
    guard let name = document.pages.lazy.compactMap({ $0.pdf?.attachment }).first,
      let data = document.attachments[name], let source = PDFDocument(data: data)
    else { return nil }
    self.document = document
    self.attachment = name
    self.source = source
  }

  /// The document page that shows a page of the PDF.
  private func documentIndex(of pdfPage: PDFPage?) -> Int? {
    guard let pdfPage else { return nil }
    let index = source.index(for: pdfPage)
    return document.pages.firstIndex {
      $0.pdf == PDFPageReference(attachment: attachment, index: index)
    }
  }

  /// The PDF page a document page shows.
  private func pdfPage(of page: Page) -> PDFPage? {
    guard let reference = page.pdf, reference.attachment == attachment else { return nil }
    return source.page(at: reference.index)
  }

  /// The PDF's outline.
  public var outline: [PDFOutlineItem] {
    guard let root = source.outlineRoot else { return [] }
    return items(under: root)
  }

  private func items(under node: PDFOutline) -> [PDFOutlineItem] {
    (0..<node.numberOfChildren).compactMap { node.child(at: $0) }.map { child in
      let nested = items(under: child)
      let destination =
        child.destination ?? (child.action as? PDFActionGoTo)?.destination
      return PDFOutlineItem(
        title: child.label ?? "", page: documentIndex(of: destination?.page),
        children: nested.isEmpty ? nil : nested)
    }
  }

  /// The links on a document page.
  ///
  /// - Parameter pageIndex: The index in ``Document/pages``.
  /// - Returns: The links with an area and a destination, topmost last.
  public func links(onPage pageIndex: Int) -> [PDFLink] {
    guard document.pages.indices.contains(pageIndex),
      let page = pdfPage(of: document.pages[pageIndex])
    else { return [] }
    let size = document.pages[pageIndex].size
    return page.annotations.compactMap { annotation in
      let target: PDFLinkTarget
      if let destination = annotation.destination, let index = documentIndex(of: destination.page) {
        target = .page(index)
      } else if let goTo = annotation.action as? PDFActionGoTo,
        let index = documentIndex(of: goTo.destination.page)
      {
        target = .page(index)
      } else if let url = (annotation.action as? PDFActionURL)?.url ?? annotation.url {
        target = .url(url)
      } else {
        return nil
      }
      return PDFLink(rect: Self.rect(annotation.bounds, on: page, size: size), target: target)
    }
  }

  /// Finds text in the PDF, case and diacritics aside.
  ///
  /// - Parameter text: The text to find; blank text finds nothing.
  /// - Returns: One hit per match, in reading order, skipping matches on pages the document
  ///   no longer shows.
  public func search(_ text: String) -> [PDFSearchHit] {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
    return source.findString(text, withOptions: [.caseInsensitive, .diacriticInsensitive])
      .compactMap { match in
        guard let page = match.pages.first, let index = documentIndex(of: page) else {
          return nil
        }
        let size = document.pages[index].size
        let rects = match.selectionsByLine().flatMap { line in
          line.pages.map { Self.rect(line.bounds(for: $0), on: $0, size: size) }
        }
        let context = Self.context(of: match, on: page)
        return PDFSearchHit(page: index, rects: rects, context: context)
      }
  }

  /// The match with some of the text around it, on one line.
  private static func context(of match: PDFSelection, on page: PDFPage) -> String {
    let matched = match.string ?? ""
    let all = page.string ?? ""
    guard let range = all.range(of: matched) else { return matched }
    let start =
      all.index(range.lowerBound, offsetBy: -30, limitedBy: all.startIndex) ?? all.startIndex
    let end = all.index(range.upperBound, offsetBy: 30, limitedBy: all.endIndex) ?? all.endIndex
    return all[start..<end].split(whereSeparator: \.isNewline).joined(separator: " ")
  }

  /// Converts a rectangle from PDF space (origin at the bottom left of the crop box) to the
  /// page's coordinates, the way ``PDFBackground/draw(_:size:in:dirtyRect:)`` places the page.
  private static func rect(_ rect: CGRect, on page: PDFPage, size: PageSize) -> CGRect {
    guard let reference = page.pageRef else { return rect }
    let area = CGRect(x: 0, y: 0, width: size.width, height: size.height)
    let placed = rect.applying(
      reference.getDrawingTransform(.cropBox, rect: area, rotate: 0, preserveAspectRatio: true))
    return CGRect(
      x: placed.minX, y: size.height - placed.maxY, width: placed.width, height: placed.height)
  }
}

/// The pages a reader jumped from, so going back returns to where they were.
///
/// Pages are remembered by identity, not position, so Back still finds a page after pages
/// were moved, and skips one that was deleted.
public struct PageHistory<PageID: Hashable & Sendable>: Equatable, Sendable {
  private var stack: [PageID] = []
  /// The pages Back came from, so Forward can return to them until another jump is made.
  private var forwardStack: [PageID] = []

  /// Creates an empty history.
  public init() {}

  /// Whether there is a page to go back to.
  ///
  /// - Parameter pages: The identities of the document's pages, in order.
  /// - Returns: `true` if a page left earlier is still in the document.
  public func canGoBack(among pages: [PageID]) -> Bool {
    stack.contains { pages.contains($0) }
  }

  /// Records the page being left. Jumping to the page already shown records nothing.
  ///
  /// - Parameters:
  ///   - page: The page being left.
  ///   - destination: The page jumped to.
  public mutating func record(leaving page: PageID, for destination: PageID) {
    guard page != destination, stack.last != page else { return }
    stack.append(page)
    forwardStack.removeAll()
  }

  /// Whether there is a page to go forward to.
  ///
  /// - Parameter pages: The identities of the document's pages, in order.
  /// - Returns: `true` if a page Back returned from is still in the document.
  public func canGoForward(among pages: [PageID]) -> Bool {
    forwardStack.contains { pages.contains($0) }
  }

  /// Takes the page Back returned from, remembering `current` so Back can return to it.
  ///
  /// - Parameters:
  ///   - pages: The identities of the document's pages, in order.
  ///   - current: The page being left.
  /// - Returns: The position in `pages` of the page to go to, or `nil` if there is none.
  public mutating func goForward(among pages: [PageID], from current: PageID) -> Int? {
    while let page = forwardStack.popLast() {
      if let index = pages.firstIndex(of: page) {
        stack.append(current)
        return index
      }
    }
    return nil
  }

  /// Takes the page to return to, forgetting the deleted pages left after it.
  ///
  /// - Parameters:
  ///   - pages: The identities of the document's pages, in order.
  ///   - current: The page being left, kept for Forward; `nil` to keep nothing.
  /// - Returns: The position in `pages` of the most recently left page that still exists, or
  ///   `nil` if there is none.
  public mutating func goBack(among pages: [PageID], from current: PageID? = nil) -> Int? {
    while let page = stack.popLast() {
      if let index = pages.firstIndex(of: page) {
        if let current { forwardStack.append(current) }
        return index
      }
    }
    return nil
  }
}
