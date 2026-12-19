import KakimoKit
import SwiftUI

/// A document window's content: its pages on a scrollable canvas.
struct DocumentView: View {
  /// The margin around the page, in points.
  private let margin: CGFloat = 24

  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      PageView(size: .a4)
        .padding(margin)
    }
    .defaultScrollAnchor(.top)
    .background(Color(nsColor: .underPageBackgroundColor))
  }
}

/// One blank page, drawn at 100 % zoom.
struct PageView: View {
  /// The page size.
  let size: PageSize

  var body: some View {
    Rectangle()
      // Paper stays white in dark mode, as on printed pages; night mode is task 6.4.
      .fill(.white)
      .frame(width: size.width, height: size.height)
      .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
      .accessibilityLabel("Blank page")
  }
}

#Preview {
  DocumentView()
}
