# Kakimo

> A native Mac app to handwrite and annotate PDFs with a stylus, with the full toolset of Xournal++ and a modern macOS interface.

**Status: early development.** Milestones M1 to M7 are done: the drawing engine (M1), the document model (M2) and PDF annotation (M3): documents have pages, layers, paper backgrounds and templates, save as `.kakimo` packages with autosave, versions and crash recovery, and annotate PDFs with outline, links, search, text selection, highlights, and PDF, PNG and SVG export; stroke styles, shapes, geometry tools, selection with transforms and the vertical space tool (M4); text boxes, images, links and LaTeX formulas (M5); the thumbnails sidebar, page layouts, presentation, night mode and real-scale calibration (M6); input settings (stylus and mouse button mapping, palm rejection), customizable toolbars, editable keyboard shortcuts, JavaScript plugins and French (M7). From M8, the bundled `kakimo` command-line tool exports documents to PDF; signed and notarized releases come next. See the [roadmap](docs/roadmap.md).

## Why

[Xournal++](https://xournalpp.github.io) is the most complete tool to write by hand and annotate PDFs, but on a Mac it does not feel like a Mac app, stylus support through GTK is limited, and installing it means working around Gatekeeper. Native note apps have no geometry tools, LaTeX or layers. Kakimo brings that toolset to a native, signed Mac app.

## Features

What works now:

- **Writing**: a pressure-sensitive pen, from a tablet pen, a mouse or a Force Touch trackpad; strokes are smoothed and widened by pressure as you draw.
- **Erasing**: a partial eraser that cuts strokes where it passes, and a stroke eraser that removes whole strokes, both in the toolbar; flipping a stylus to its eraser end erases without changing tools, with the eraser selected in the toolbar (the partial eraser while another tool is selected).
- **Stroke styles**: each stroke keeps its own color (a palette or any custom color), opacity, width, line style (solid, dashed, dotted, dash-dot) and fill, set from the toolbar's Style popover; the Default Tool button returns to thin black ink.
- **Shapes**: Tools ▸ Shapes and the toolbar's Shapes menu draw a line, rectangle, ellipse, arrow, double arrow or axes by dragging (⇧ keeps a square or circle and forces 15° lines, ⌥ draws from the centre, ⌘ inverts grid snapping), and a spline through clicked knots: dragging from a knot sets its tangent, Delete removes the last knot, the arrows move it, R and S turn and scale its tangent, and a double click, Return, Esc or going to another page ends it. Shape Recognition draws freehand and, when the pen lifts, replaces a stroke that resembles a line (made exactly horizontal or vertical when nearly so), triangle, rectangle, quadrilateral or ellipse with the clean shape; lines drawn one after the other that close a triangle or a quadrilateral become it, and a line followed by a "V" at its end becomes an arrow, in one undo step. Shapes are ordinary vector strokes, drawn as the pen or as the highlighter.
- **Geometry**: Tools ▸ Geometry ▸ Set Square shows or hides a set square on the current page over the selected tool, with millimetre and degree marks: pen, highlighter and whiteout strokes started on an edge are drawn straight along it, and a press inside drags it; a two-finger rotation or R/⇧R turns it, a pinch over it or S/⇧S scales it, the arrows move it (⇧ along its own legs, ⌥ finer) and M marks its corner on the page. The compass is set by dragging from its centre, then draws arcs along its circle and, from a press inside it, lines along a radius; drag its centre or use the arrows to move it, S/⇧S to scale it. Snap to Grid and Snap to 15° Angles (Tools menu and the Geometry menu, remembered across launches) constrain shapes, spline knots, selection moves and the vertical space tool; on grid and dot paper the snapping grid is the paper's own, and Settings ▸ Drawing ▸ Snapping sets the grid and rotation tolerances and whether recognized shapes snap to the grid.
- **Selection**: the toolbar's Selection menu and the Tools menu select with a click (Select Object), a dragged rectangle or a freehand lasso, on every visible layer at once. Strokes, shapes, text boxes, pictures and formulas are all selectable; a click hits within a few points of thin ink at any zoom, anywhere inside a rectangle, an ellipse, a closed loop or a filled stroke, and anywhere in a text box, picture or formula, the topmost one winning (a line drawn inside an empty rectangle is picked before the rectangle). With Select Object, pressing an unselected object selects it and drags it at once, and dragging on empty paper draws a selection rectangle. Selected items are outlined and boxed; Shift adds to the selection and ⌘-click adds or removes one item; a rectangle or lasso drawn up to the page's edge also catches ink past it; a click on empty paper, Esc, or picking another tool clears it. Handles on the box resize (corners keep the proportions, Shift frees them; edges stretch one side) and rotate (the round handle above, Shift or Snap to 15° Angles for 15° steps), and the pointer shows what each one does; dragging inside the box moves the selection. With Snap to Grid on, a move snaps the box's top-left corner and a resize the dragged edge to the grid (⌥ inverts it). The arrow keys nudge the selection by 3 points (⌥ 1, ⇧ 10). A double click on a text box edits it in place, on a formula opens its editor. Edit menu: Cut, Copy and Paste use the system clipboard (also across documents, pictures and formulas included; a paste lands in place, or steps aside when the original is still there), Delete (or the Delete key), Select All (everything on the visible layers of the page), Duplicate (⌘D). Arrange menu: bring to front or back, forward or backward, recolor, stroke width. Control-click, or a right-click when the right button is assigned to nothing (the default), opens a context menu with Cut, Copy, Paste, Duplicate, Delete, Select All and Arrange, selecting the item under the pointer first. Each action undoes in one ⌘Z, and the selection stays after it.
- **Vertical space**: Tools ▸ Vertical Space (⌃⌘V) moves the ink of the active layer and the page's text boxes, pictures and formulas below the press with the pointer, live: dragging down opens space (what passes the bottom flows onto the next page, added if needed), dragging up removes it, and with ⌥ what is above the press moves instead. With Snap to Grid the press snaps to the grid. One ⌘Z undoes it.
- **Highlighter and whiteout**: a translucent marker that leaves the ink underneath visible, and whiteout strokes that hide it in the paper's own color (white over a PDF, like correction tape).
- **Laser pointer**: a dot with a fading trail that points at the page without drawing on it.
- **Undo and redo**: unlimited, for strokes and erasures, with ⌘Z and ⇧⌘Z.
- **Layers**: the toolbar's Layers button opens a panel to add a layer above the active one, pick the active layer (new strokes and erasers work on it), show or hide a layer, rename it (double-click) and merge it into the layer below; every layer operation can be undone.
- **Pages**: the Page menu adds a page after the current one (⇧⌘N), before it or at the end, duplicates, deletes (⇧⌘⌫) or moves the current page (⌥⌘↑ and ⌥⌘↓); every page operation can be undone.
- **Thumbnails**: the toolbar's Thumbnails button or View > Thumbnails (⌥⌘2) opens a sidebar with a picture of every page, which follows each edit and undo; click one to go to that page, drag one to reorder the pages (undoable).
- **Layers**: the Layer menu and the layers panel add a layer above (⌥⌘L) or below the active one, delete (⌥⇧⌘L), duplicate, reorder, merge down, rename, show or hide one or all layers, and step to the next (⌥⌘]) or previous (⌥⌘[) layer; thumbnails have a context menu for page operations. Undoing a move or transform selects the objects again.
- **Paper**: the Page menu sets the current page's pattern (plain, ruled, ruled with margin, grid, dots, isometric), paper color (white, cream, yellow, blue, gray) and size (A3, A4, A5, US Letter, US Legal, portrait or landscape), undoably; Apply Paper to All Pages copies the paper to every page.
- **Templates**: the Page menu saves the current page's size and paper as a named template, applies a template to the page, opens a new window from one, and picks the template new pages and documents start from. Templates are kept across launches.
- **Zoom and scroll**: pinch on a trackpad, scroll with the trackpad or mouse, and use the View menu's Zoom In (⌘+), Zoom Out (⌘-), Actual Size (⌘0) and Zoom to Fit (⌘9), from 25 % to 400 %.
- **Text**: the Text tool places a text box with a click and edits it in place; clicking a box edits it again, Esc or a click elsewhere ends the edit. The Style popover sets font, size, bold, alignment and color. Text boxes are saved with the page, undoable, and File > Export as PDF and PNG draw them (as real, selectable text in the PDF; SVG export does not include them yet).
- **Images**: File > Insert Image… (⇧⌘I) places a picture on the page; so do pasting one (⌘V) and dropping a file or a picture on the page, and File > Screenshot of Area… (⌥⇧⌘5) captures a part of the screen with the system's tool (macOS may ask for the Screen Recording permission). The Image tool places a picture chosen from a file where you click. With a selection tool, click a picture to select and move it, drag a corner to resize it (⌥ stretches it), and press Delete to remove it. Pictures are stored untouched in the `.kakimo` package and drawn at full resolution in PDF and PNG exports (SVG export leaves them out for now).
- **LaTeX formulas**: the Formula tool (toolbar) opens a sheet where you type LaTeX; the preview follows your typing, with the installed `pdflatex` or `tectonic` or, without TeX, a built-in renderer for common math. Click the page to place a formula, click one again to edit or delete it. Each formula keeps its source and a cached PDF in the `.kakimo` package, so documents open, print and export to PDF and PNG on a Mac without TeX (SVG export leaves formulas out for now).
- **Links**: a text box takes a link in the Style popover, and a selected picture through Edit > Link… (⌘K); ⌘-click (or the Hand tool) opens it. Links are saved with the page and become clickable links in File > Export as PDF.
- **PDF**: File > Open on a PDF makes a document with one page per PDF page, drawn as the paper under your ink; the PDF is stored inside the `.kakimo` package, and long PDFs scroll without building every page. The toolbar's Outline and Search button shows the PDF's outline, and Find in PDF (⌘F) searches its text and highlights every match; both jump to the page. Links in the PDF are followed with a click of the Hand tool (which drags the pages when you drag) or a ⌘-click, and Go > Back (⌘[) returns to the page you jumped from, wherever it has moved since (deleted pages are skipped). The Select Text tool picks PDF text by dragging (⌥-drag takes a rectangle), or a word or a line with a double or triple click; a floating bar and the Edit menu copy it (⌘C), highlight it (⇧⌘H), underline it (⇧⌘U) or strike it through (⌥⇧⌘X), with strokes in the highlighter's or the pen's style that you can erase and select like any ink. ⌘G and ⇧⌘G step through the search results, and Page > Append PDF Pages… adds the pages of another PDF at the end. File > Export as PDF flattens the annotations into a PDF, and Export as PNG or SVG writes one image per page, or one per layer: SVG strokes are vector paths.
- **Command line**: the app bundle carries a `kakimo` tool at `Kakimo.app/Contents/Helpers/kakimo`; `kakimo export doc.kakimo --pdf out.pdf` writes a document as a flattened PDF without opening the app, with the same pages as File > Export as PDF (PDF pages, highlights, strokes and shapes, text boxes, pictures, formulas and links; hidden layers are left out). `kakimo --help` lists the options; the tool exits with 0 on success, 1 if the document cannot be read or the PDF cannot be written, and 2 on a usage error.
- **Layouts**: the View menu's Page Layout arranges pages in a single column, in pairs, in one horizontally scrolling row, or in 2 to 6 columns; pages of different sizes line up on their top edge.
- **Presentation**: View > Start Presentation (⌥⌘P) shows the current page alone, fitted to the window and in full screen, with the laser pointer following the pointer. The arrow keys, Page Up and Page Down, Space, Return, Home and End (so a clicker) change page; Esc ends the presentation and gives back the tool you had. The input settings still apply: palm rejection, and the stylus and mouse buttons keep their assigned tools.
- **Night mode and real scale**: View > Night Mode (⌥⌘N) inverts the pages on screen only; exports are never inverted. In Settings > Display, match the calibration bar to a ruler, and Actual Size then shows pages at their printed size with a centimetre ruler.
- **Files**: documents open and save as `.kakimo` packages, with File > Open Recent, autosave in place, Revert To > Browse All Versions, and recovery of unsaved work after a crash or force quit.
- **Tools**: the toolbar shows one button per main tool, plus the Shapes, Selection and Geometry pull-downs, which show the chosen tool's symbol highlighted while it is active, so exactly one tool looks selected; every tool button has a name for VoiceOver and a tooltip with its shortcut. The Tools menu lists every tool with a shortcut: ⌃⌘ and a letter (P pen, H highlighter, E eraser, ⇧E stroke eraser, W whiteout, T text, I image, X formula, O, R and G select object, rectangle and lasso, Y select text, V vertical space, A hand, ⇧P laser pointer, U set square, M compass, 0 default tool) and, as in Xournal++, ⌘1 to ⌘8 for shape recognition, rectangle, ellipse, arrow, double arrow, axes, line and spline. The toolbar's Colors and Widths controls (in the toolbar's overflow or placed with Customize Toolbar) give the selected tool and the selection a color from the palette and one of five preset sizes (the same steps as Xournal++ for the pen, the highlighter and the erasers); the number keys 1 to 0 pick the first ten palette colors. Each tool keeps its color, size, line style and fill across windows and launches, and the shape tools can draw as the pen or as the highlighter. The pointer is a dot in the pen's color, or a circle the size of the eraser.
- **Go menu**: Previous Page (⌃⌘↑), Next Page (⌃⌘↓), First Page (⇧⌃⌘↑), Last Page (⇧⌃⌘↓), Go to Page… (⌥⌘G), Next and Previous Annotated Page (⌥⌃⌘↓/↑), Back (⌘[) and Forward (⌘]). The page under the middle of the window is the current page as you scroll, and a "Page x of y" badge shows it. The middle mouse button is the Hand by default. The Laser Pointer has a pen or highlighter style, a color, a size and a fade-out time in Settings > Drawing.
- **Customizable toolbar**: View > Customize Toolbar… opens a sheet to hide, show and reorder the toolbar's controls, including the Thumbnails, Page Layout, Night Mode and Start Presentation buttons, and View > Show Floating Toolbox floats a glass palette of the main tools over the document; drag its handle to move it. The layout and the toolbox's place are remembered between launches; controls added by an update appear in a saved layout, while those you hid stay hidden.
- **Drawing settings**: in Settings > Drawing, turn pressure sensitivity off or tune its minimum and multiplier, steady the line by averaging the latest points (arithmetic or weighted) and a dead zone, ignore short, quick accidental strokes, choose the pointer (dot, arrow or hidden) and the tool the Default Tool command selects. Arrange > Line Style and Fill restyle the selected strokes.
- **Input settings**: in Settings > Input, give each stylus barrel button, the stylus eraser end and the mouse's right and middle buttons a tool (selected tool, pen, eraser, stroke eraser or nothing; the eraser end defaults to the selected eraser); the assignment applies whatever tool is selected. Palm rejection ignores the trackpad and mouse while a pen is near the tablet, so a resting palm does not draw, select or follow a link. Two-finger trackpad scrolling keeps scrolling the pages.
- **Keyboard shortcuts**: in Settings > Shortcuts, click a menu command's shortcut and press new keys; it takes effect at once and is kept across launches. A combination already used by another command, or reserved by macOS or a standard menu, is refused with a message; Delete removes a shortcut and Reset restores the default.
- **Plugins**: JavaScript plugins add commands to the Plugins menu that read and edit the current page (strokes, text, pages), each command one undo step. Kakimo ships a sample plugin, Date Stamp (Insert Date, Frame Page); others go in the folder Plugins > Show Plugins Folder opens, then Plugins > Reload Plugins. The API is in [`docs/plugins.md`](docs/plugins.md).

- **Localization**: the app, its menus, dialogs, undo names and error messages are available in English and French, following the system language. The translations live in one String Catalog, `Kakimo/Localizable.xcstrings`; the packages look their sentences up in it at run time.

Planned (see the [roadmap](docs/roadmap.md)): signed and notarized releases, built by CI once the signing credentials are set up.

## Install

Not released yet. Kakimo will require macOS 26 or later and ship as a signed and notarized app.

## How it works

- **App** (`Kakimo.xcodeproj`): SwiftUI, with AppKit for the drawing view and tablet events; documents are SwiftUI `DocumentGroup` documents, which SwiftUI backs with `NSDocument` (autosave, versions, crash recovery). AppKit reads and saves documents on background queues, so the app passes them across as `KakimoKit`'s `DocumentContents` values and never waits for the main thread. `Info.plist` declares the `.kakimo` package type.
- **KakimoKit** (`KakimoKit/`): a Swift package with the document model and the drawing engine, independent of the UI.
- **LaTeX** (`KakimoKit`): `LaTeXRenderer` typesets a formula into a cropped one-page PDF with `pdflatex` or `tectonic` when either is installed (found on `PATH`, in `/Library/TeX/texbin` or in Homebrew's folders), run with shell escape off in a temporary folder; a missing package is reported by name. Without TeX, a built-in math-only renderer draws the common subset of TeX math (scripts, fractions, roots, Greek letters, symbols, large operators) with Core Text, and names any command it does not know. `LaTeXPreview` renders as the formula is typed, dropping formulas replaced before they finish.
- **Input**: `InputSettings` (`KakimoKit`) holds palm rejection and the button-to-tool assignments, which the app saves in the user defaults and edits in the Settings window; the page's AppKit view turns `NSEvent`s from a tablet pen, a mouse or a Force Touch trackpad into `KakimoKit` strokes, whose points keep position, pressure, tilt and time; debug builds can show the latest sample in an overlay, off by default (`defaults write io.github.enzoblain.Kakimo showsInputOverlay -bool YES`).
- **Plugins** (`KakimoKit`): `PluginHost` loads plugin folders (a `plugin.json` manifest and a script), runs each script in its own JavaScriptCore context with a `kakimo` object as its only API, and runs the commands they register against a document; see [`docs/plugins.md`](docs/plugins.md).
- **Rendering** (Core Graphics): `BackgroundRenderer` draws each page's paper at any zoom, keeping lines at least one device pixel wide; `StrokeRenderer` draws the strokes over it as one filled outline per stroke, smoothed with a Catmull-Rom spline and widened by pressure, while drawing and after.
- **PDF**: PDFKit for rendering, outline, links, search and text selection; annotations live in Kakimo's layers and are flattened on export by `PDFExporter` (`KakimoKit`).
- **Command line** (`KakimoCLI/`): a tool target linked to `KakimoKit`, embedded by the app's Embed Command Line Tool phase in `Contents/Helpers` (not `Contents/MacOS`, where `kakimo` would collide with the app's `Kakimo` executable on a case-insensitive volume). Its `main.swift` only calls `CommandLineTool` (`KakimoKit`), which reads the package like the app does and exports it with the same `PDFExporter`.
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

### Project structure

```
Kakimo.xcodeproj/   Xcode project of the app (the Kakimo scheme is shared)
Kakimo/             app sources: SwiftUI, with AppKit where needed
KakimoCLI/          the `kakimo` command-line tool, embedded in the app bundle
KakimoTests/        app tests, hosted in the running app (documents through NSDocument)
KakimoKit/          Swift package: document model and drawing engine, no UI code
  Sources/KakimoKit/
  Tests/KakimoKitTests/
docs/               roadmap, file format specification and contribution guidelines
.github/workflows/  CI: commit titles, secret scan, format, tests and app build
.githooks/          local git hooks (commit messages, secrets, branch rules)
```

Contribution rules (Conventional Commits, branches, reviews) are in [`CLAUDE.md`](CLAUDE.md) and [`docs/agents/`](docs/agents/).

## Acknowledgements

Kakimo's feature set is inspired by [Xournal++](https://github.com/xournalpp/xournalpp). No code is taken from it.

## License

Kakimo is free software, released under the [GNU General Public License v3.0](LICENSE).
