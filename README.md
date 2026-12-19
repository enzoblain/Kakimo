# Kakimo

> A native Mac app to handwrite and annotate PDFs with a stylus, with the full toolset of Xournal++ and a modern macOS interface.

**Status: early development.** The drawing engine prototype (milestone M1) is done: a document window holds one page you can write on, erase, undo and zoom. Documents are not saved yet; multi-page documents, backgrounds and layers come next (M2), see the [roadmap](docs/roadmap.md).

## Why

[Xournal++](https://xournalpp.github.io) is the most complete tool to write by hand and annotate PDFs, but on a Mac it does not feel like a Mac app, stylus support through GTK is limited, and installing it means working around Gatekeeper. Native note apps have no geometry tools, LaTeX or layers. Kakimo brings that toolset to a native, signed Mac app.

## Features

What works now, on a single page:

- **Writing**: a pressure-sensitive pen, from a tablet pen, a mouse or a Force Touch trackpad; strokes are smoothed and widened by pressure as you draw.
- **Erasing**: a partial eraser that cuts strokes where it passes, and a stroke eraser that removes whole strokes, both in the toolbar; flipping a stylus to its eraser end erases without changing tools.
- **Stroke styles**: each stroke keeps its own color (a palette or any custom color), opacity, width, line style (solid, dashed, dotted, dash-dot) and fill, set from the toolbar's Style popover; the Default Tool button returns to thin black ink.
- **Shapes**: the toolbar's Shapes menu draws a line, rectangle, ellipse, arrow, double arrow or axes by dragging, and a spline through clicked points (double click ends it); Shape Recognition draws freehand and, when the pen lifts, replaces a stroke that resembles a line, rectangle or ellipse with the clean shape. Shapes are ordinary vector strokes.
- **Geometry**: the toolbar's Geometry menu lays a set square on the page (drag its body to move it, two-finger rotate to turn it) and draws straight lines along its edges; the compass is set by dragging from its center, then draws arcs along its circle (drag its center to move it). Snap to Grid and Snap to 15° Angles constrain shape endpoints and directions, and 15° snapping also applies to the set square.
- **Highlighter and whiteout**: a translucent marker that leaves the ink underneath visible, and opaque white strokes that hide it.
- **Laser pointer**: a dot with a fading trail that points at the page without drawing on it.
- **Undo and redo**: unlimited, for strokes and erasures, with ⌘Z and ⇧⌘Z.
- **Zoom and scroll**: pinch on a trackpad, scroll with the trackpad or mouse, and use the View menu's Zoom In (⌘+), Zoom Out (⌘-), Actual Size (⌘0) and Zoom to Fit (⌘9), from 25 % to 400 %.

Planned, in order (see the [roadmap](docs/roadmap.md)): pages with paper backgrounds and layers, saving and autosave, PDF annotation and export, selection, text, images and LaTeX, display modes and presentation, customizable toolbars and shortcuts.

## Install

Not released yet. Kakimo will require macOS 26 or later and ship as a signed and notarized app.

## How it works

- **App** (`Kakimo.xcodeproj`): SwiftUI, with AppKit for the drawing view and tablet events; documents are `NSDocument`s (autosave, versions, crash recovery).
- **KakimoKit** (`KakimoKit/`): a Swift package with the document model and the drawing engine, independent of the UI.
- **Input**: the page's AppKit view turns `NSEvent`s from a tablet pen, a mouse or a Force Touch trackpad into `KakimoKit` strokes, whose points keep position, pressure, tilt and time; `StrokeRenderer` (Core Graphics) draws them as one filled outline per stroke, smoothed with a Catmull-Rom spline and widened by pressure, while drawing and after. Debug builds show the latest sample in an overlay.
- **PDF**: PDFKit for rendering, outline, links, search and text selection; annotations live in Kakimo's layers and are flattened on export.
- **File format**: an open, documented package format (to be described in `docs/file-format.md`).

## Development

Requires Xcode 26 or later. After cloning, enable the repository's git hooks:

```bash
git config core.hooksPath .githooks
```

Open `Kakimo.xcodeproj` in Xcode and run the `Kakimo` scheme, or use the command line to test the core, build the app and check formatting:

```bash
swift test --package-path KakimoKit
xcodebuild -project Kakimo.xcodeproj -scheme Kakimo -destination 'platform=macOS' build
swift format lint --recursive --strict .
```

Formatting follows [`.swift-format`](.swift-format); `swift format --recursive --in-place .` fixes it.

### Project structure

```
Kakimo.xcodeproj/   Xcode project of the app (the Kakimo scheme is shared)
Kakimo/             app sources: SwiftUI, with AppKit where needed
KakimoKit/          Swift package: document model and drawing engine, no UI code
  Sources/KakimoKit/
  Tests/KakimoKitTests/
docs/               roadmap and contribution guidelines
.github/workflows/  CI: commit titles, secret scan, format, tests and app build
.githooks/          local git hooks (commit messages, secrets, branch rules)
```

Contribution rules (Conventional Commits, branches, reviews) are in [`CLAUDE.md`](CLAUDE.md) and [`docs/agents/`](docs/agents/).

## Acknowledgements

Kakimo's feature set is inspired by [Xournal++](https://github.com/xournalpp/xournalpp). No code is taken from it.

## License

Kakimo is free software, released under the [GNU General Public License v3.0](LICENSE).
