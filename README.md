# Kakimo

> A native Mac app to handwrite and annotate PDFs with a stylus, with the full toolset of Xournal++ and a modern macOS interface.

**Status: early development.** The drawing engine (milestone M1) and the document model (M2) are done: documents have pages, layers, paper backgrounds and templates, and save as `.kakimo` packages with autosave, versions and crash recovery. PDF opening, outline, links, search, text selection and PDF export, printing and PNG and SVG export are in (M3), see the [roadmap](docs/roadmap.md).

## Why

[Xournal++](https://xournalpp.github.io) is the most complete tool to write by hand and annotate PDFs, but on a Mac it does not feel like a Mac app, stylus support through GTK is limited, and installing it means working around Gatekeeper. Native note apps have no geometry tools, LaTeX or layers. Kakimo brings that toolset to a native, signed Mac app.

## Features

What works now:

- **Writing**: a pressure-sensitive pen, from a tablet pen, a mouse or a Force Touch trackpad; strokes are smoothed and widened by pressure as you draw.
- **Erasing**: a partial eraser that cuts strokes where it passes, and a stroke eraser that removes whole strokes, both in the toolbar; flipping a stylus to its eraser end erases without changing tools.
- **Undo and redo**: unlimited, for strokes and erasures, with ⌘Z and ⇧⌘Z.
- **Layers**: the toolbar's Layers button opens a panel to add a layer above the active one, pick the active layer (new strokes and erasers work on it), show or hide a layer, rename it (double-click) and merge it into the layer below; every layer operation can be undone.
- **Pages**: the Page menu adds a page at the end (⇧⌘N), duplicates, deletes or moves the current page (⌥⌘↑ and ⌥⌘↓); every page operation can be undone.
- **Paper**: the Page menu sets the current page's pattern (plain, ruled, ruled with margin, grid, dots, isometric), paper color (white, cream, yellow, blue, gray) and size (A4, A5, US Letter, portrait or landscape), undoably.
- **Templates**: the Page menu saves the current page's size and paper as a named template, applies a template to the page, opens a new window from one, and picks the template new pages and documents start from. Templates are kept across launches.
- **Zoom and scroll**: pinch on a trackpad, scroll with the trackpad or mouse, and use the View menu's Zoom In (⌘+), Zoom Out (⌘-), Actual Size (⌘0) and Zoom to Fit (⌘9), from 25 % to 400 %.
- **PDF**: File > Open on a PDF makes a document with one page per PDF page, drawn as the paper under your ink; the PDF is stored inside the `.kakimo` package, and long PDFs scroll without building every page. The toolbar's sidebar button shows the PDF's outline, and Find in PDF (⌘F) searches its text and highlights every match; both jump to the page. Links in the PDF are followed with the Hand tool or a ⌘-click, and Go > Back (⌘[) returns to the page you jumped from. The Select Text tool picks PDF text to copy (⇧⌘C) or highlight (⇧⌘H); highlights are saved with the page. File > Export as PDF flattens the annotations into a PDF, and Export as PNG or SVG writes one image per page, or one per layer: SVG strokes are vector paths.
- **Command line**: the app bundle carries a `kakimo` tool at `Kakimo.app/Contents/Helpers/kakimo`; `kakimo export doc.kakimo --pdf out.pdf` writes a document as a flattened PDF without opening the app.
- **Files**: documents open and save as `.kakimo` packages, with File > Open Recent, autosave in place, Revert To > Browse All Versions, and recovery of unsaved work after a crash or force quit.

Planned, in order (see the [roadmap](docs/roadmap.md)): selection, shapes and geometry tools (set square, compass, grid snapping), text, images and LaTeX, display modes and presentation, customizable toolbars and shortcuts.

## Install

Not released yet. Kakimo will require macOS 26 or later and ship as a signed and notarized app.

## How it works

- **App** (`Kakimo.xcodeproj`): SwiftUI, with AppKit for the drawing view and tablet events; documents are SwiftUI `DocumentGroup` documents, which SwiftUI backs with `NSDocument` (autosave, versions, crash recovery). AppKit reads and saves documents on background queues, so the app passes them across as `KakimoKit`'s `DocumentContents` values and never waits for the main thread. `Info.plist` declares the `.kakimo` package type.
- **KakimoKit** (`KakimoKit/`): a Swift package with the document model and the drawing engine, independent of the UI.
- **Input**: the page's AppKit view turns `NSEvent`s from a tablet pen, a mouse or a Force Touch trackpad into `KakimoKit` strokes, whose points keep position, pressure, tilt and time; debug builds show the latest sample in an overlay.
- **Rendering** (Core Graphics): `BackgroundRenderer` draws each page's paper at any zoom, keeping lines at least one device pixel wide; `StrokeRenderer` draws the strokes over it as one filled outline per stroke, smoothed with a Catmull-Rom spline and widened by pressure, while drawing and after.
- **PDF**: PDFKit for rendering, outline, links, search and text selection; annotations live in Kakimo's layers and are flattened on export.
- **File format**: an open, documented package format: a `.kakimo` folder holding the document as JSON and its attachments as plain files, specified in [`docs/file-format.md`](docs/file-format.md).

## Development

Requires Xcode 26 or later. After cloning, enable the repository's git hooks:

```bash
git config core.hooksPath .githooks
```

Open `Kakimo.xcodeproj` in Xcode and run the `Kakimo` scheme, or use the command line to test the core, build the app, run the app's tests (opening, saving and autosaving documents through `NSDocument`, inside the running app) and check formatting:

```bash
swift test --package-path KakimoKit
xcodebuild -project Kakimo.xcodeproj -scheme Kakimo -destination 'platform=macOS' build
xcodebuild -project Kakimo.xcodeproj -scheme Kakimo -destination 'platform=macOS' test
swift format lint --recursive --strict .
```

Formatting follows [`.swift-format`](.swift-format); `swift format --recursive --in-place .` fixes it.

Releases are built by CI from a `vX.Y.Z` tag: a Developer ID signed, notarized DMG attached to a GitHub release. [`docs/release.md`](docs/release.md) covers the one-time setup, cutting a release and running `scripts/release.sh` locally.

### Project structure

```
Kakimo.xcodeproj/   Xcode project of the app (the Kakimo scheme is shared)
Kakimo/             app sources: SwiftUI, with AppKit where needed
KakimoCLI/          the `kakimo` command-line tool, embedded in the app bundle
KakimoTests/        app tests, hosted in the running app (documents through NSDocument)
KakimoKit/          Swift package: document model and drawing engine, no UI code
  Sources/KakimoKit/
  Tests/KakimoKitTests/
docs/               roadmap, file format specification, release guide and contribution guidelines
scripts/            release.sh: signed, notarized DMG build
.github/workflows/  CI (commit titles, secret scan, format, tests and app build) and the tag-triggered release
.githooks/          local git hooks (commit messages, secrets, branch rules)
```

Contribution rules (Conventional Commits, branches, reviews) are in [`CLAUDE.md`](CLAUDE.md) and [`docs/agents/`](docs/agents/).

## Acknowledgements

Kakimo's feature set is inspired by [Xournal++](https://github.com/xournalpp/xournalpp). No code is taken from it.

## License

Kakimo is free software, released under the [GNU General Public License v3.0](LICENSE).
