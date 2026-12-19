import SwiftUI

/// The application entry point.
@main
struct KakimoApp: App {
  var body: some Scene {
    // A plain window group until task 2.5 moves documents to NSDocument, which brings
    // opening, saving, autosave and versions.
    WindowGroup("Untitled") {
      DocumentView()
    }
    .defaultSize(width: 900, height: 1000)
  }
}
