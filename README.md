# Kakimo

> A native Mac app to handwrite and annotate PDFs with a stylus, with the full toolset of Xournal++ and a modern macOS interface.

**Status: early development.** Nothing is usable yet; see the [roadmap](docs/roadmap.md).

## Why

[Xournal++](https://xournalpp.github.io) is the most complete tool to write by hand and annotate PDFs, but on a Mac it does not feel like a Mac app, stylus support through GTK is limited, and installing it means working around Gatekeeper. Native note apps have no geometry tools, LaTeX or layers. Kakimo brings that toolset to a native, signed Mac app.

## Features

Planned, in order (see the [roadmap](docs/roadmap.md)): pressure-sensitive pen and erasers, pages with paper backgrounds and layers, PDF annotation and export, selection, shapes and geometry tools (set square, compass, grid snapping), text, images and LaTeX, display modes and presentation, customizable toolbars and shortcuts.

## Install

Not released yet. Kakimo will require macOS 26 or later and ship as a signed and notarized app.

## How it works

- **App** (`Kakimo.xcodeproj`): SwiftUI, with AppKit for the drawing view and tablet events; documents are `NSDocument`s (autosave, versions, crash recovery).
- **KakimoKit** (`KakimoKit/`): a Swift package with the document model and the drawing engine, independent of the UI.
- **PDF**: PDFKit for rendering, outline, links, search and text selection; annotations live in Kakimo's layers and are flattened on export.
- **File format**: an open, documented package format (to be described in `docs/file-format.md`).

## Development

Requires Xcode 27 or later. After cloning, enable the repository's git hooks:

```bash
git config core.hooksPath .githooks
```

Commands (available once the project skeleton is in place):

```bash
swift test --package-path KakimoKit
xcodebuild -project Kakimo.xcodeproj -scheme Kakimo -destination 'platform=macOS' build
swift format lint --recursive --strict .
```

Contribution rules (Conventional Commits, branches, reviews) are in [`CLAUDE.md`](CLAUDE.md) and [`docs/agents/`](docs/agents/).

## Acknowledgements

Kakimo's feature set is inspired by [Xournal++](https://github.com/xournalpp/xournalpp). No code is taken from it.

## License

Kakimo is free software, released under the [GNU General Public License v3.0](LICENSE).
