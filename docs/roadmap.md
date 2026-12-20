# Roadmap

The task breakdown of Kakimo. Every agent picks a task here, works only on it in a session of its own, and updates its status in its own pull request.

Last updated: 2026-12-21.

A dependency on a task of another milestone is met once that milestone is merged into `main`.

Before each task, study how Xournal++ does it (see `CLAUDE.md`). Status: ⬜ to do, 🔄 in progress, ✅ done, ✂️ cut.

## Milestones
| # | Milestone | Done when | Status |
|---|-----------|-----------|--------|
| M1 | Drawing engine prototype | One page can be written on with a pressure-sensitive pen, erased, undone and zoomed, in the launched app | ✅ |
| M2 | Document model | Multi-page documents with backgrounds and layers save, reopen, autosave and recover after a crash | ✅ |
| M3 | PDF | A PDF opens, gets annotated, and exports to PDF, PNG and SVG; its outline, links, search and text selection work | ✅ |
| M4 | Selection, shapes and geometry | Strokes can be selected and transformed; shapes, stroke styles, set square, compass and grid snapping work | ✅ |
| M5 | Text, images and LaTeX | Text boxes, images, links, screenshots and LaTeX formulas can be placed, edited and exported | ✅ |
| M6 | Display | Thumbnails, page layouts, presentation, full screen, night mode and real-scale calibration work | ✅ |
| M7 | Customization and input | Toolbars, toolbox and shortcuts are customizable, plugins run, the app is in English and French, stylus and mouse buttons are mappable | ✅ |
| M8 | Command line and distribution | A signed, notarized release is built by CI and the bundled CLI exports documents | 🔄 (8.1 on `main`; 8.2 waits for the signing secrets) |
| M9 | Xournal++ parity | Every row of `docs/parity.md` is ✅ (or marked out of scope with a reason) and was checked in the running app | ⬜ |

## M1 — Drawing engine prototype
Feature branch: `feature/drawing-engine`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 1.1 | Project skeleton: Xcode app, `KakimoKit` package, CI build and format (hard) | — | `chore/drawing-engine-skeleton` | `Kakimo.xcodeproj`, `Kakimo/`, `KakimoKit/`, `.github/workflows/ci.yml`, `.swift-format`, README | The four commands of `CLAUDE.md` pass locally and in CI with the guard step removed; the app launches an empty document window | ✅ |
| 1.2 | Stroke model and tablet input: points with pressure, tilt and time, from `NSEvent` (hard) | 1.1 | `feat/drawing-engine-input` | `KakimoKit/Sources/.../Stroke*`, drawing view | Unit tests cover the stroke model; a debug overlay shows pressure from a tablet or trackpad force | ✅ |
| 1.3 | Pen rendering with pressure width and smoothing, Core Graphics, on one page | 1.2 | `feat/drawing-engine-pen` | renderer, drawing view | Strokes render while drawing and after; a test draws a fixed stroke into an image and compares it to a reference; frame time is logged under 8 ms on a 500-stroke page | ✅ |
| 1.4 | Erasers: partial (splits strokes) and whole stroke | 1.3 | `feat/drawing-engine-eraser` | `KakimoKit` geometry, tools | Unit tests split and remove strokes correctly; both erasers work in the app, including the stylus eraser tip | ✅ |
| 1.5 | Unlimited undo and redo through `UndoManager` | 1.3 | `feat/drawing-engine-undo` | `KakimoKit` commands, document | ⌘Z and ⇧⌘Z undo and redo strokes and erasures; unit tests on the command stack | ✅ |
| 1.6 | Zoom and scroll: pinch, trackpad, ⌘+ and ⌘-, zoom to fit | 1.3 | `feat/drawing-engine-zoom` | drawing view | Strokes stay sharp at 400 %; pinch and menu zoom center correctly; ink latency unchanged | ✅ |

## M2 — Document model
Feature branch: `feature/document-model`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 2.1 | Pages: add, delete, duplicate, reorder, page appended at the end | 1.4, 1.5, 1.6 | `feat/document-model-pages` | `KakimoKit` model, app | Unit tests on page operations, all undoable; menu commands in the app | ✅ |
| 2.2 | Backgrounds and paper: plain, ruled, ruled with margin, grid, dots, isometric; sizes and colors | 2.1 | `feat/document-model-backgrounds` | renderer, page settings | Each background renders at every zoom; snapshot tests per background | ✅ |
| 2.3 | Layers: add, hide, merge, rename, active layer | 2.1 | `feat/document-model-layers` | model, layers panel | Unit tests; strokes go to the active layer; hidden layers do not render | ✅ |
| 2.4 | File format: package with JSON, attachments, version, spec in `docs/file-format.md` (hard) | 2.3 | `feat/document-model-format` | `KakimoKit` coding, `docs/file-format.md` | Round-trip tests (save, load, compare) on documents with every element; spec matches the code | ✅ |
| 2.5 | `NSDocument` integration: open, save, autosave, versions, crash recovery, recent files | 2.4 | `feat/document-model-nsdocument` | app document | Killing the app mid-edit and relaunching restores the document; Browse All Versions works | ✅ (app tests in CI; GUI hand check pending, see PR #25) |
| 2.6 | Page templates: save a page setup as a template, new document from template | 2.2 | `feat/document-model-templates` | model, settings | A template applies to new pages and documents; persisted across launches | ✅ |

## M3 — PDF
Feature branch: `feature/pdf`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 3.1 | Open a PDF as page backgrounds, PDF attached to the document | 2.2, 2.5, 2.6 | `feat/pdf-open` | model, renderer | A 200-page PDF opens and scrolls smoothly; it is stored in the document package | ✅ |
| 3.2 | Outline, clickable links, search, back navigation | 3.1 | `feat/pdf-navigation` | sidebar, PDFKit bridge | Outline and links jump to the right page; search highlights results; ⌘[ goes back | ✅ |
| 3.3 | Text selection, highlight and copy of PDF text | 3.1 | `feat/pdf-text` | tools | Selected text copies to the pasteboard; highlights are saved as annotations | ✅ |
| 3.4 | Export to PDF with annotations flattened, and printing | 3.1 | `feat/pdf-export` | export | Exported PDF opens in Preview with every stroke and keeps the original text selectable | ✅ |
| 3.5 | Export to PNG and SVG, whole document or layer by layer | 3.4 | `feat/pdf-image-export` | export | Snapshot tests on exported images; SVG strokes are vector paths | ✅ |

## M4 — Selection, shapes and geometry
Feature branch: `feature/selection-shapes`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 4.1 | Selection: lasso, rectangle, tap an object, across layers | 2.2, 2.5, 2.6 | `feat/selection-shapes-select` | tools, hit testing | Unit tests on hit testing; selection is visible and works on every layer | ✅ |
| 4.2 | Transform: move, resize, rotate, copy, paste, duplicate, z-order, recolor, resize stroke width | 4.1 | `feat/selection-shapes-transform` | `KakimoKit` model | Model operations on `Page` (`KakimoKit`): each is undoable and covered by a test. App wiring is task 4.7 | ✅ |
| 4.3 | Vertical space tool | 4.1 | `feat/selection-shapes-space` | tools | Inserting space moves everything below, across pages when needed | ✅ |
| 4.4 | Stroke styles and tools: dashes, dots, fill, opacity, color palette, highlighter, whiteout eraser, laser pointer, default tool | 1.4, 1.5, 1.6 | `feat/selection-shapes-styles` | tools, renderer, toolbar | Each style renders and saves; snapshot tests | ✅ |
| 4.5 | Shape tools: line, rectangle, ellipse, arrow, double arrow, axes, spline, and shape recognition | 4.4 | `feat/selection-shapes-shapes` | tools, `KakimoKit` recognition | Recognition tests on recorded strokes; each shape tool draws a vector shape | ✅ |
| 4.6 | Geometry: grid snapping, 15° rotation snapping, set square, compass | 4.5 | `feat/selection-shapes-geometry` | tools, overlays | Snapping tests; set square and compass draw along their edge and arc | ✅ |
| 4.7 | Selection in the app: handles to move, resize and rotate, Edit menu copy/paste/duplicate (system clipboard), Arrange menu for z-order, recolor and stroke width | 4.2 | `feat/selection-shapes-transform-ui` | tools, menus, app | A user can select strokes and transform them from the canvas and menus; each action undoes with ⌘Z | ✅ |

## M5 — Text, images and LaTeX
Feature branch: `feature/text-media`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 5.1 | Text boxes: font, bold, size, alignment, editing in place | 4.2, 4.3, 4.6 | `feat/text-media-text` | tools, renderer | Text saves, reloads and exports to PDF as text | ✅ |
| 5.2 | Images: insert, paste, drag and drop, resize; screenshot of an area | 4.2 | `feat/text-media-images` | tools, model | Images are stored in the package and export at full resolution | ✅ |
| 5.3 | Links on objects | 4.2 | `feat/text-media-links` | model, tools | A link opens its URL and survives PDF export | ✅ |
| 5.4 | LaTeX engine: `tectonic` or `pdflatex` when installed, math-only fallback otherwise, debounced preview renderer (hard) | 5.1 | `feat/text-media-latex` | `KakimoKit` LaTeX | A formula renders with and without TeX installed; a clear message when a package is missing | ✅ |
| 5.5 | LaTeX in documents: page-level `latex` list in the file format (source, packages, position, size, color, cached PDF so documents open without TeX), a LaTeX tool and an editor sheet with live preview through `LaTeXPreview`, editing again, undo, PDF and PNG export | 5.1, 5.4 | `feat/text-media-latex-editor` | model, file format, tools, editor | A user places a formula, sees it update while typing, edits it again; it saves, reloads without TeX and exports to PDF | ✅ |

## M6 — Display
Feature branch: `feature/display`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 6.1 | Thumbnails sidebar with drag to reorder | 2.2, 2.5, 2.6 | `feat/display-thumbnails` | sidebar | Thumbnails update after edits; dragging reorders pages, undoably | ✅ |
| 6.2 | Layouts: page pairs, horizontal scrolling, several columns | 2.2, 2.5, 2.6 | `feat/display-layouts` | layout | Each layout works with mixed page sizes | ✅ |
| 6.3 | Presentation and full screen, laser pointer in presentation | 4.4 | `feat/display-presentation` | app | Presentation shows one page, navigates with arrows and clicker keys | ✅ |
| 6.4 | Night mode of the document and real-scale calibration | 2.2, 2.5, 2.6 | `feat/display-night-scale` | renderer, settings | Night mode inverts the page without touching exports; 100 % shows a ruler at real size after calibration | ✅ |

## M7 — Customization and input
Feature branch: `feature/customization`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 7.1 | Input: palm rejection, finger and trackpad scrolling, stylus and mouse buttons mapping, eraser tip | 1.4, 1.5, 1.6 | `feat/customization-input` | input, settings | Each button maps to a tool in Settings; resting the palm does not draw | ✅ |
| 7.2 | Customizable toolbars and floating toolbox | 4.2, 4.3, 4.6 | `feat/customization-toolbars` | toolbar, toolbox | Toolbar customization sheet works; toolbox floats and remembers its place | ✅ |
| 7.3 | Editable keyboard shortcuts | 4.2, 4.3, 4.6 | `feat/customization-shortcuts` | settings, menus | A changed shortcut works and persists; conflicts are reported | ✅ |
| 7.4 | Plugins in JavaScriptCore: API, loading, sample plugin (hard) | 4.2, 4.3, 4.6 | `feat/customization-plugins` | `KakimoKit` plugins, `docs/plugins.md` | The sample plugin adds a menu command that edits the document; API documented | ✅ |
| 7.5 | Localization: English and French | 6.1, 6.2, 6.3, 6.4 | `feat/customization-localization` | String Catalog | Every string is localized; the app runs fully in French | ✅ |

## M8 — Command line and distribution
Feature branch: `feature/distribution`.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 8.1 | Bundled command-line tool for export | 3.2, 3.3, 3.4, 3.5 | `feat/distribution-cli` | CLI target | `kakimo export doc.kakimo --pdf out.pdf` works from the app bundle | ✅ |
| 8.2 | Signing, notarization and release workflow in CI (hard) | 8.1 | `ci/distribution-release` | release workflow, `.env.example`, `docs/release.md` | A tag builds a notarized DMG attached to a GitHub release; `spctl -a -v` accepts the app | ⬜ |

## M9 — Xournal++ parity
Feature branch: `feature/xournal-parity`.

Every task makes Kakimo behave like Xournal++ for its rows of [`docs/parity.md`](parity.md), adapted to macOS. Re-check each row against the code first (some were fixed by #66), implement the ❌ and 🟡 rows, set each row to ✅ (or to out of scope with a reason) in `docs/parity.md`, and list the 🖐 rows the owner should check on screen.

| # | Task | Depends on | Branch | Files | Done when | Status |
|---|------|------------|--------|-------|-----------|--------|
| 9.1 | Selection: picking, editing, keyboard, handles, context menu (hard) | 5.5 | `feat/parity-selection` | selection, input view | Rows of §1–2 in `docs/parity.md` are ✅ | ✅ |
| 9.2 | Pen, highlighter and erasers: sizes, presets, pressure, smoothing, cursors | 9.1 | `feat/parity-pen` | tools, settings | Rows of §3–5 are ✅, and the §2 row "Change size / line style / fill of selection" (line style and fill, handed over by 9.1) | ✅ |
| 9.3 | Shapes, recognizer, geometry and vertical space (hard) | 9.2 | `feat/parity-shapes` | shapes, geometry | Rows of §6–8 are ✅ | ✅ |
| 9.4 | Text, LaTeX, images, links | 9.3 | `feat/parity-objects` | text, LaTeX, images | Rows of §9–12 are ✅, and the §2 rows "Rotation of images/text" and "Change font of selected text" (handed over by 9.1) | ✅ |
| 9.5 | Hand, laser, undo, navigation and current page | 9.4 | `feat/parity-navigation` | navigation, document view | Rows of §13, §14 and §19 are ✅ or ⏭, the two ⏭ rows being handed to 9.6 and 9.11 | ✅ |
| 9.6 | Pages and layers | 9.5 | `feat/parity-pages-layers` | pages, layers, sidebar | Rows of §15–16 are ✅, and the §14 row "Undo selects the restored objects" (handed over by 9.5); §15–16 rows that need the format, the PDF or the settings are ⏭ and handed to 9.7, 9.9 and 9.10 | ✅ |
| 9.7 | PDF tools | 9.6 | `feat/parity-pdf` | PDF | Rows of §17 are ✅, and the §15 row "Append new PDF pages" (handed over by 9.6) | ✅ |
| 9.8 | View: zoom, layouts, presentation, modes | 9.7 | `feat/parity-view` | document view | Rows of §18 are ✅, except the two settings rows "Night mode / recolour pages" (custom colours) and "Scroll beyond page edges", handed to 9.10 | ✅ |
| 9.9 | Files and export options | 9.8 | `feat/parity-files` | export, document | Rows of §20 are ✅, and the §15 row "Backgrounds" (isometric graph) and the §16 row "Background pseudo-layer" (handed over by 9.6) | ✅ |
| 9.10 | Input, customisation and saved settings | 9.9 | `feat/parity-input` | input, settings | Rows of §21–22 are ✅, the editable colour palette (handed over by 9.2), and the §15 rows "Auto-add empty last page", "Paper format dialog" (custom size) and "Paper colour" (free chooser) (handed over by 9.6), and the §2 row "Line width on resize" (the Preserve line width setting, handed over by 9.1), and the §20 row "Autoload last document on start" (a setting, handed over by 9.9), and the §18 rows "Night mode / recolour pages" (custom dark/light colours) and "Scroll beyond page edges" (extra scroll space setting) (handed over by 9.8). Rows cut as ⏭ by decision (PR #77): device test area, NSToolbar customization palette, pointer-following floating toolbox, Lua-style plugin manager | ✅ |
| 9.11 | Menus, shortcuts, status bar, sidebar, cursors, accessibility (hard) | 9.10 | `feat/parity-menus` | menus, shortcuts | Rows of §23–26 are ✅, and the §19 row "Arrow keys scroll, Shift+arrows by page, Space/Shift+Space by screen" (handed over by 9.5) | ✅ |

## Later
- iPad version, sharing `KakimoKit` (scope note, plus tard).
- Automatic updates (Sparkle or equivalent) once releases exist.
