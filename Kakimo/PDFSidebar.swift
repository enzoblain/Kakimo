import KakimoKit
import SwiftUI

/// What the PDF sidebar lists.
enum SidebarMode: Hashable {
  case outline
  case search
}

/// The sidebar of a document with a PDF: its outline, and a search through its text.
struct PDFSidebar: View {
  /// The PDF's outline and text.
  let navigator: PDFNavigator
  /// What the sidebar lists.
  @Binding var mode: SidebarMode
  /// The text being searched for.
  @Binding var query: String
  /// Whether the search field has the keyboard focus.
  var searchFocused: FocusState<Bool>.Binding
  /// The search results, kept by the owner so the pages can highlight them.
  let hits: [PDFSearchHit]
  /// The result the reader is on, an index into the hits.
  let selectedHit: Int?
  /// Called with the page an outline entry leads to.
  let onOpenPage: (Int) -> Void
  /// Called with a search result, to show it.
  let onOpenHit: (Int) -> Void

  var body: some View {
    VStack(spacing: 8) {
      Picker("Sidebar", selection: $mode) {
        Text("Outline").tag(SidebarMode.outline)
        Text("Search").tag(SidebarMode.search)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      switch mode {
      case .outline: outline
      case .search: search
      }
    }
    .padding(8)
    .frame(width: 240)
    .background(.regularMaterial)
  }

  @ViewBuilder private var outline: some View {
    let items = navigator.outline
    if items.isEmpty {
      ContentUnavailableView("No Outline", systemImage: "list.bullet.indent")
    } else {
      List(items, children: \.children) { item in
        Button(item.title) { if let page = item.page { onOpenPage(page) } }
          .buttonStyle(.plain)
          .disabled(item.page == nil)
      }
      .listStyle(.sidebar)
    }
  }

  @ViewBuilder private var search: some View {
    TextField("Search", text: $query)
      .textFieldStyle(.roundedBorder)
      .focused(searchFocused)
      .onSubmit { if !hits.isEmpty { onOpenHit(selectedHit.map { ($0 + 1) % hits.count } ?? 0) } }
    if query.trimmingCharacters(in: .whitespaces).isEmpty {
      Spacer()
    } else if hits.isEmpty {
      ContentUnavailableView.search(text: query)
    } else {
      List(Array(hits.enumerated()), id: \.element.id) { index, hit in
        Button {
          onOpenHit(index)
        } label: {
          VStack(alignment: .leading) {
            Text(hit.context).lineLimit(2)
            Text("Page \(hit.page + 1)").font(.caption).foregroundStyle(.secondary)
          }
        }
        .buttonStyle(.plain)
        .listRowBackground(index == selectedHit ? Color.accentColor.opacity(0.25) : nil)
      }
      .listStyle(.sidebar)
    }
  }
}
