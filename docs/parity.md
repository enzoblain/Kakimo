# Kakimo ↔ Xournal++ behaviour parity checklist

Reference: Xournal++ `master` cloned 2026-12-20 (1.3 development line, same behaviour as 1.2.x for everything below), read from `ui/mainmenubar.xml`, `src/core/control/actions/ActionProperties.h`, `ToolHandler.cpp`, `tools/EditSelection.cpp`, `tools/Selector.cpp`, `gui/PageViewFindObjectHelper.h`, `gui/PageView.cpp`, `gui/XournalView.cpp` (keys), `tools/*Handler.cpp`, `settings/Settings.cpp`, `ui/settings.glade`, `ui/exportSettings.glade`, `ui/sidebar.ui`, `resources-templates/toolbar.ini.in`.
Kakimo: `~/Projects/Kakimo` working tree at `61635cf` (read only, another agent is editing).

Scope: only what `Projet.md` puts in "Dans". Out of scope and skipped: audio (Play Object, record), `.xopp/.xoj`, touch drawing, music staves, image editing.

Status legend: ✅ same behaviour · 🟡 partial or different (how) · ❌ missing · 🖐 needs a hand test (what to do, what to expect) · ⏭ out of scope or handed to another task (why, in the row).
Paths: `App/` = `Kakimo/`, `Kit/` = `KakimoKit/Sources/KakimoKit/`. `SIV` = `Kakimo/StrokeInputView.swift`, `DV` = `Kakimo/DocumentView.swift`.

Counts are at the end.

---

## 1. Selection (tools, picking)

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Selection tools available | Select Rectangle (Ctrl+Shift+R), Select Region/lasso (Ctrl+Shift+G), Select Multi-Layer Rectangle, Select Multi-Layer Region, Select Object (Ctrl+Shift+O) | Same tools in a Tools menu and toolbar; one set of tools, all multi-layer (the scope note asks for selection across layers) | ✅ Select Object ⌃⌘O, Rectangle ⌃⌘R, Lasso ⌃⌘G in the Tools menu and the toolbar's Selection menu | `ToolCatalog`, `Kit/KeyboardShortcuts` |
| Tap an object to select it | Select Object: nearest element within 5 pt of the click (`ACTION_RADIUS = 5`, distance to centerline minus half width; 0 inside an image/text/LaTeX box) | The **topmost** element within a few screen points wins, as in Keynote and Notes (owner's choice in #66) | ✅ strokes, text boxes, pictures and formulas, reach constant on screen | `Kit/HitTesting.hit`, `SIV.finishSelection` |
| Tap with the rectangle or lasso tool | A drag shorter than 10 px counts as a tap and selects the object under it | Same | ✅ (3 pt slop) | `SIV.finishSelection` (`isTap`) |
| Click inside an unfilled shape (rectangle/ellipse outline) | Not selected: only the outline within 5 pt counts | Mac users expect a click inside a shape to pick it | ✅ inside of closed and filled shapes picks them; ink inside an empty shape is picked first | `Kit/HitTesting.isClosed`, `hit` |
| Rectangle selection rule | Element selected only if **all its points** are inside the rectangle (images/text: 4 corners inside); a rectangle touching the page edge extends to infinity | Selects what the rectangle **touches**, as Finder and Keynote do (owner's choice in #66); page-edge extension kept | ✅ | `Kit/HitTesting.strokes(in:of:)`, `SIV.finishSelection` (`beyondPage`) |
| Lasso selection rule | All points inside the outline; outline touching the page edge extends past it | Same | ✅ | `Kit/HitTesting.strokes(inLasso:of:)`, `SIV.finishSelection` |
| Element types a selection can hold | Strokes, text, images, LaTeX, links, all together | Same | ✅ strokes, text boxes, pictures and formulas together (links live on text boxes and pictures) | `Kit/Page.selection`, `Page.selectedObjects` |
| Layers searched (standard tools) | Active layer only | Every visible layer (scope note: "sélection sur plusieurs calques") | ✅ | `Kit/HitTesting.select(from:)` |
| Multi-layer tools | Search from the top layer down, keep the **first layer** that has hits and make it the active layer | Kakimo's tools pick on every visible layer at once and leave the active layer alone, so ink on several layers moves together | ✅ | `Kit/HitTesting` |
| Hidden layers | Never selected | Same | ✅ | `Kit/Page.select(_:extending:)` |
| Shift-click / Shift-drag adds to selection | Shift adds to the current selection (same page only) | Shift adds, ⌘ toggles (Finder/Keynote) | ✅ Shift adds; ⌘-click adds or removes one element (a ⌘-click on a link still opens it) | `SIV.toggleSelection`, `Kit/Page.select` |
| Empty click clears selection | Yes | Same | ✅ | `SIV.finishSelection` (empty `picked`) |
| Escape clears selection | Yes (`XournalView::onKeyPressEvent`) | Same | ✅ | `SIV.cancelOperation` |
| Only one selection in the document | One `EditSelection` for the whole document | Same | ✅ selecting on a page clears every other page's selection | `DV.clearSelections(except:)` |
| Switching to a drawing tool | Selection is finalized/cleared | Same | ✅ | `DV` tool change |
| Select All | Ctrl+A selects every element of the active layer of the current page | ⌘A in Edit menu and context menu; every visible layer, as the selection tools | ✅ | `SIV.selectAll`, `Kit/Page.selectAll` |
| Selection colour | Settings colour, dashed box | System accent colour | ✅ accent colour, dashed box, translucent halo on strokes | `SIV.drawSelection` |

## 2. Selection (editing)

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Move by dragging **anywhere inside the bounding box** | Yes (`CURSOR_SELECTION_MOVE` inside the box) | Same, open-hand cursor inside the box | ✅ | `SIV.grip(at:extending:)`, `SIV.resetCursorRects` |
| Move snaps to the grid | Nearest box corner snaps to grid when grid snapping is on; Alt inverts | The box's top-left corner snaps; Option inverts | ✅ | `SelectionGeometry.move(dx:dy:gridSpacing:)`, `SIV.pendingEdit` |
| Drag selection onto another page | Selection follows the pointer and is moved to that page | Out of scope for M9: each page is its own view, so a drag cannot leave it; Cut and Paste (or the context menu) move a selection to another page | ⏭ out of scope (reason in the adaptation column) | — |
| Edge panning while dragging | Scrolls when the pointer nears the window edge (speed setting) | Goes with dragging onto another page | ⏭ out of scope (same reason) | — |
| Live preview while dragging | Selection redrawn at its new place | Same | ✅ semi-transparent preview with box | `SIV.drawPreview` |
| 8 resize handles | 4 corners + 4 sides | Same, with resize cursors | ✅ handles with the system's frame-resize cursors, crosshair on the rotation handle | `SelectionGeometry.handle(at:)`, `SIV.resetCursorRects` |
| Corner resize keeps aspect ratio | Corners scale uniformly (single factor `f`); sides stretch one axis | Shift frees the corners | ✅ | `SelectionGeometry.edit(keepsAspectRatio:)` |
| Mirroring by dragging past the opposite edge | Allowed (negative scale) | Not kept: text boxes, pictures and formulas are upright rectangles that cannot be mirrored, so a mixed selection would only flip its ink; the scale stops at 5 % instead | ⏭ out of scope (reason in the adaptation column) | `SelectionGeometry.minimumScale` |
| Resize snaps to the grid | Moving edge snaps | Same; Option inverts | ✅ | `SelectionGeometry.edit(gridSpacing:)` |
| Line width on resize | Scaled with the selection unless "Preserve line width" setting | Settings ▸ Drawing ▸ Keep line width when resizing (on by default) | ✅ | `Kit/StrokeTransform.transformed(by:)` |
| Rotation handle | Round handle to the **right** of the box; drag rotates around centre; cursor turns | Above the box on a stem, as in Keynote | ✅ | `SelectionGeometry.position(.rotate)` |
| Rotation snapping | Angle snaps to 15° multiples within tolerance (0.30) when Rotation Snapping is on (Edit menu toggle) | The "Snap to 15° Angles" toggle, or Shift while dragging | ✅ | `SIV.pendingEdit`, `SelectionGeometry.edit(snapsAngle:)` |
| Rotation of images/text | Elements rotate with the selection (strokes; images/text via transformation) | Text boxes, pictures and formulas turn around the centre with the ink but stay upright: a rotated frame needs a file-format change, part of the objects task 9.4 | ✅ the rotation handle turns text boxes, pictures and formulas (a new `angle` in file format 7); selection frames and hit tests use the turned outline's bounding box | `Kit/Page+Transform.transformSelection`, `Kit/TextBox.frame` |
| Delete key deletes the selection | Delete key / Edit ▸ Delete / red ✕ button at the box's top-left | ⌫ and ⌦, Edit ▸ Delete, context menu | ✅ | `SIV.keyDown`, `Kit/Page.deleteSelection` |
| Delete button on the selection | ✕ handle left of the box | Not Mac-like; ⌫ and the context menu's Delete instead | ✅ (adaptation) | `SIV.contextMenu` |
| Arrow keys nudge | 3 px; Alt = 1 px; Shift = 10 px; one undo step each; keeps selection in view | Same; Option = small, Shift = large | ✅ | `SIV.keyDown`, `SelectionGeometry.nudge` |
| Cut | Ctrl+X | ⌘X, context menu | ✅ | `SIV.cut`, `Kit/Page.cutSelection` |
| Copy | Ctrl+C, internal + system clipboard (also as image/text for other apps) | ⌘C, context menu; other apps get the ink as a PNG | ✅ (the PNG holds the ink only, not text boxes or pictures) | `SIV.copy`, `StrokePasteboard.png(of:)` |
| Paste | Ctrl+V pastes Xournal++ elements, text (as text box) or image; result is a live selection on the current page | ⌘V, context menu | ✅ elements in place (or offset next to the original), a picture or plain text (as a selected text box) in the page's centre | `DV.paste(into:)`, `Kit/Page.paste` |
| Duplicate | None in menu (copy+paste) | ⌘D Edit ▸ Duplicate, context menu | ✅ (Mac addition) | `DV.selectionActions.duplicate`, `Kit/Page.duplicateSelection` |
| Arrange: Bring to Front / Forward / Backward / Send to Back | Edit ▸ Arrange Selection | Arrange menu, Keynote shortcuts, context menu | ✅ | `App/ArrangeCommands.swift`, `Kit/Page.reorderSelection` |
| Move selection to layer above/below | Edit ▸ Move Selection Layer Up/Down | Arrange menu and context menu: Move to Layer Above/Below (nearest visible layer) | ✅ | `ArrangeCommands`, `Kit/Page.moveSelectionToLayer(up:)` |
| Change colour of selection | Picking a colour in the toolbar recolours the selection | The toolbar's Colors control and Arrange ▸ Color | ✅ | `ArrangeCommands`, `Kit/Page.recolorSelection` |
| Change size / line style / fill of selection | Toolbar size, line style and fill apply to the selection | Widths: the toolbar's Widths control and Arrange ▸ Stroke Width; line style and fill go with the tool styles of task 9.2 | ✅ widths, line style and fill: Arrange menu, and the Style popover applies a chosen line style or fill to the selection | `ArrangeCommands`, `Kit/Page.setSelectionDash`, `setSelectionFill` |
| Change font of selected text | Font button applies to selected text | The Style popover on a text box; for a selected box it belongs to the text task 9.4 | ✅ Style popover on a selected text box (font, size, Bold, Italic, alignment, colour, link), one undo step | `DV.selectedText`, `Kit/Page.restyleSelectedText` |
| Double-click a selected text / LaTeX / link | Opens it for editing (text tool / LaTeX dialog / link dialog) | Same; links through Edit ▸ Link… (⌘K) | ✅ | `SIV.editObject(at:)` |
| Right-click / context menu | No canvas menu (right button = mapped tool) | Control-click, or right-click while the right button is assigned to nothing (the default): Cut, Copy, Paste, Duplicate, Delete, Select All, Arrange (order and layer); the element under the pointer is selected first | ✅ | `SIV.showContextMenu(for:)`, `SIV.contextMenu` |
| Undo of each selection edit | One step per move/resize/rotate/recolor | ⌘Z | ✅ | `Kit/Page+Transform.editSelection` |
| Selection kept after an edit | Yes | Same | ✅ (cleared after undo, since references are positional) | `Kit/Page+Transform.editSelection` |

## 3. Pen

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Pen tool selectable from menu and shortcut | Tools ▸ Pen, Ctrl+Shift+P | Tools menu + shortcut (e.g. single key P on the canvas, or ⌃⌘P) | ✅ Tools ▸ Pen ⌃⌘P, toolbar and toolbox | `ToolCommands`, `Kit/KeyboardShortcuts` |
| Thickness presets | 5 sizes: very fine 0.42, fine 0.85, medium 1.41, thick 2.26, very thick 5.67 pt (menu Pen Options + toolbar) | Same presets in the Style popover + slider | ✅ five presets (0.42–5.67 pt) as toolbar buttons and in the Style popover, plus the slider | `ToolSizes.pen`, `StyleControls.presets`, `QuickWidths` |
| Colour palette | Palette file (GIMP .gpl, editable in Settings), toolbar colour buttons, custom colour chooser | Same; system colour panel | ✅ editable palette (add, rename, recolour, reorder, remove), GIMP `.gpl` import and export, reset; keys 1–0 pick its first ten colours | `App/PaletteSettingsView.swift`, `Kit/ColorPalette` |
| Number keys pick palette colours | 1–9, 0 pick colours 1–10 | Same when the canvas has focus | ✅ 1–9 and 0 pick the first ten swatches while a drawing tool is selected | `SIV.keyDown`, `DV.applyQuickColor` |
| Opacity | Pen has no opacity (only fill opacity); highlighter is translucent | Slider | ✅ (Kakimo extra: 10–100 %) | `StyleControls` |
| Pressure sensitivity | On/off setting, minimum pressure (0.05), pressure multiplier | Same in Settings ▸ Input | ✅ Settings ▸ Drawing: on/off, minimum pressure, multiplier | `DrawingSettings.adjustedPressure`, `SIV.add` |
| Pressure from trackpad Force Touch | n/a | Force Touch pressure | ✅ (Kakimo extra) 🖐 press harder on a Force Touch trackpad: line thickens | `SIV.pressureChange` |
| Stroke stabilizer / smoothing | Settings: averaging method (none, arithmetic, velocity Gaussian), preprocessor (deadzone, inertia), buffer size, cusp detection, finalize stroke | Same in Settings | ✅ none, arithmetic or weighted averaging over 2–20 points, plus a dead zone; cusp detection, inertia and finalize-stroke are not kept (the renderer already smooths with Catmull-Rom) | `DrawingSettings.smoothed`, `keeps`, `SIV.add` |
| Line styles | Standard, dashed, dash-dot, dotted | Same | ✅ | `Kit/Pen.Dash` |
| Fill | Toggle + fill opacity (closed area of the stroke) | Same | ✅ fill slider (0 = off) | `Kit/StrokeRenderer.fillArea` |
| Tap without moving draws a dot | Yes | Same | 🖐 click once with the pen: a dot should appear | `SIV.end` |
| Ignore short accidental strokes (stroke filter) | Setting: time/length limits, "try to select object first" on tap | Same | ✅ Settings ▸ Drawing: longest length and time ignored (off by default so a tap still draws a dot); "try to select object first" is not kept | `DrawingSettings.drops`, `SIV.end` |
| Tool settings remembered per tool | Each tool keeps its own colour/size; saved across launches | Same | ✅ each tool's colour, width, dash and fill saved across windows and launches | `DrawingSettingsStore.styles`, `DV.pens` |
| Pen cursor | Small dot in the pen colour (setting: dot, arrow, none; highlight cursor position) | Same | ✅ dot in the pen colour sized to the line, system arrow or none (Settings ▸ Drawing); cursor-position highlight is not kept | `SIV.toolCursor` |
| Default tool button | Resets to the configured default tool (Settings ▸ Tools) | Same | ✅ resets to the default tool chosen in Settings ▸ Drawing, with its default style | `DV.resetToDefaultTool` |

## 4. Highlighter

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Tool, menu, shortcut | Tools ▸ Highlighter, Ctrl+Shift+H | Tools menu + shortcut | ✅ Tools ▸ Highlighter ⌃⌘H | `ToolCommands` |
| Sizes | 1, 2.83, 8.5, 19.84, 30 pt presets | Presets | ✅ five presets (1–30 pt) and a slider | `ToolSizes.highlighter` |
| Look | Translucent, no pressure, overlapping parts of one stroke not darker | Same | ✅ multiply blend, no pressure; 🖐 draw a self-crossing highlighter stroke: crossing should not get darker | `Kit/StrokeRenderer.draw` |
| Shapes with the highlighter | Drawing types (ruler, rectangle, recognizer…) apply to the highlighter too | Same | ✅ a Pen / Highlighter choice in the Style popover when a shape tool, the spline or the recognizer is selected | `DV.shapeInk`, `DV.styleKey` |
| Fill | Highlighter fill + fill opacity | Same | ✅ fill slider for the pen and the highlighter | `StyleControls.hasFill` |

## 5. Erasers

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Eraser tool, shortcut | Tools ▸ Eraser, Ctrl+Shift+E | Tools menu + shortcut | ✅ Tools ▸ Eraser ⌃⌘E, Stroke Eraser ⇧⌃⌘E | `ToolCommands` |
| Standard eraser splits strokes | Yes | Same | ✅ | `Kit/Eraser.swift` (`.partial`) |
| Delete-stroke eraser | Yes | Same | ✅ "Stroke Eraser" | `Kit/Eraser` (`.stroke`) |
| Whiteout eraser | Eraser type that paints with the paper colour | Same | ✅ as a "Whiteout" drawing tool (paper colour, or white on PDF) | `Kit/Pen.whiteout`, `PageBackground.whiteoutColor` |
| Eraser sizes | 1, 2.83, 8.5, 12, 18 pt presets | Presets in Style popover | ✅ five presets (1–18 pt diameter) and a slider in the Style popover and the toolbar, per eraser, saved | `ToolSizes.eraser`, `SIV.eraserDiameter` |
| Eraser cursor | Circle of the eraser size | Same | ✅ circle of the eraser's size (or arrow/none per Settings) | `SIV.toolCursor` |
| Acts on active layer only | Yes | Same | ✅ | `SIV.erase(mode:to:)` |
| Does not erase text, images, LaTeX | Yes (strokes only) | Same | ✅ | `SIV.erase` |
| One undo step per gesture | Yes | Same | ✅ | `Kit/Page.beginErasure/endErasure` |
| Stylus eraser end erases | Default button config: eraser end = eraser | Same | ✅ (setting "Selected Eraser" or any tool) 🖐 flip a Wacom pen: should erase whatever tool is selected | `SIV.assignedTool`, `Kit/InputSettings` |
| Erasing a hidden active layer | n/a | — | ✅ hidden active layer is not erasable | `DV.pageView` (`strokes: []`) |

## 6. Shapes, shape recognizer

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Drawing types | Shape recognizer (Ctrl+1), rectangle (Ctrl+2), ellipse (Ctrl+3), arrow (Ctrl+4), double arrow (Ctrl+5), coordinate system (Ctrl+6), line/ruler (Ctrl+7), spline (Ctrl+8) | Tools ▸ Shape submenu with ⌘1…⌘8 (conflicts with nothing standard) | ✅ Tools ▸ Shapes and the toolbar's Shapes menu, ⌘1…⌘8 | `ToolCommands`, `Kit/KeyboardShortcuts`, `Kit/ShapeKind.swift` |
| Drawing type combines with pen/highlighter | Drawing type is a modifier of the current pen/highlighter | Same | ✅ every shape tool and the recognizer draw as the pen or as the highlighter (style popover, task 9.2) | `DV.shapeInk`, `StyleControls` |
| Rectangle/ellipse from corner to corner | Yes | Same | ✅ | `SIV.move` (`shapeAnchor`) |
| Shift = square / circle | Yes | Same | ✅ rectangle, ellipse and axes; 🖐 drag a rectangle with ⇧: it stays square | `Kit/ShapeBuilder.frame`, `SIV.move` |
| Ctrl = draw from centre | Yes | ⌥ (Mac convention for "from centre") | ✅ ⌥ draws rectangle, ellipse and axes from the press point as centre | `Kit/ShapeBuilder.frame`, `SIV.move` |
| Alt toggles grid snapping temporarily | Yes | ⌘ (⌥ is taken by "from centre") | ✅ holding ⌘ inverts grid snapping for shapes, spline knots and vertical space | `SIV.gridActive` |
| Line/arrow angle snapping | Rotation snapping (15°) when enabled | Shift forces 15° (Mac convention) | ✅ ⇧ forces 15° steps; the Rotation Snapping toggle pulls directions near a step (rotation tolerance) | `SIV.move`, `SIV.snapAngle`, `Kit/Snapping.snapAngle` |
| Arrow, double arrow | Yes | Same | ✅ | `Kit/ShapeKind.swift` |
| Coordinate system (axes) | Yes | Same | ✅ "Axes" | `ShapeKind.axes` |
| Spline: click adds knots, double-click ends | Click adds a knot, **drag sets the tangent**, double-click or Escape ends | Same; Return also ends | ✅ dragging from a new knot sets its tangent (Bézier spans); double click, Esc or Return ends; 🖐 click-drag while placing a spline: the curve bends towards the drag | `SIV.begin`/`move` (`.spline`), `Kit/ShapeBuilder.spline(knots:)`, `Kit/SplineKnot` |
| Spline: Backspace removes last knot; arrows move it; r/R rotate, s/S scale tangent | Yes | Same | ✅ Delete removes the last knot, arrows move it (⇧ 10 pt, ⌥ fine), R/⇧R turn and S/⇧S scale its tangent (⌥ fine); 🖐 while placing a spline, drag a tangent then press ⌥R: it turns by 1°, not 15° | `SIV.handleSplineKey`, `Kit/SplineKnot` |
| Spline ends when switching tool/page | Yes | Same | ✅ | `SIV.tool didSet`, `isCurrentPage didSet` |
| Shape recognizer shapes | Lines (snapped to horizontal/vertical), triangles, rectangles, circles, arrows; **multi-stroke** polygons built from successive strokes | Same | ✅ lines (within 5° of horizontal/vertical made exact), triangles, axis-aligned rectangles, other quadrilaterals, ellipses; successive lines closing a triangle or quadrilateral become it, a line then a "V" at its end becomes an arrow | `Kit/ShapeRecognizer.swift`, `SIV.recognize` |
| Recognized shapes snap to grid | Setting "Use snapping for recognized shapes" | Same | ✅ Settings ▸ Drawing ▸ Snapping ▸ "Snap recognized shapes to the grid" | `SnappingDefaults`, `ShapeRecognizer.recognize(_:after:gridSpacing:)` |
| Shape recognizer undo | Recognized stroke replaces the drawn one, one step | Same | ✅ (a joined polygon or arrow replaces its strokes in one step too) | `SIV.end`, `Kit/Page.add(_:replacing:)` |

## 7. Geometry: set square, compass, snapping

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Set square as an overlay toggle | Tools ▸ Setsquare toggles an instrument that stays while you draw with the pen | Same | ✅ Tools ▸ Geometry ▸ Set Square (⌃⌘U) and the toolbar item show or hide it over the selected tool; pen, highlighter, whiteout and recognizer presses on it move it or draw along its edges; 🖐 show it, draw with the pen across an edge: the line is straight | `DV.showsSetSquare`, `SIV.squareCatches` |
| Draw along set square edges | Pen strokes near an edge are drawn straight along it | Same | ✅ | `Kit/SetSquare.stroke(along:)` |
| Move set square | Drag with mouse/touch | Same | ✅ drag inside | `SIV.beginInstrument` |
| Rotate set square | Two-finger rotate; keys r/R (Alt = small steps) | Trackpad rotate | ✅ trackpad rotation (15° steps when snapping on); R/⇧R turn it by 15° (⌥ 1°); 🖐 show the set square and press ⌥R: it turns by 1° | `SIV.rotate(with:)`, `SIV.handleInstrumentKey` |
| Scale set square | Pinch; keys s/S | Pinch | ✅ pinch over the square scales it (elsewhere the pinch zooms); S/⇧S (⌥ fine); 🖐 pinch over the square | `SIV.magnify(with:)`, `Kit/SetSquare.scaled` |
| Move with arrow keys (Shift = along its own axes), mark origin with m | Yes | Same | ✅ arrows move it 5 pt (⌥ 0.5), ⇧ along its own legs; M marks its corner on the page with a cross | `SIV.handleInstrumentKey`, `Kit/SetSquare.moved(along:across:)` |
| Ruler marks on the set square | cm/mm marks, angle marks | Same | ✅ millimetre scale on both legs (longer every 5 mm and cm), degree marks every 5° on a half circle | `Kit/SetSquare.marks`, `SIV.drawInstruments` |
| Compass overlay | Circle with radius handle; draw arcs along the circle, radial lines | Same | ✅ press-drag sets centre and radius, drag the centre to move it, draw arcs on the circle, a press inside the circle draws along a radius; arrows move it, S/⇧S scale it | `Kit/Compass.swift`, `SIV.beginInstrument`, `SIV.handleInstrumentKey` |
| Grid snapping toggle | Edit ▸ Grid Snapping, toolbar button | Edit or View menu item | ✅ Tools ▸ Snap to Grid and the toolbar's Geometry menu, saved across launches | `ToolCommands`, `SnappingDefaults` |
| Rotation snapping toggle | Edit ▸ Rotation Snapping | Same | ✅ Tools ▸ Snap to 15° Angles and the Geometry menu, saved | `ToolCommands`, `SnappingDefaults` |
| Grid size & tolerance settings | Grid size 0.5 cm, tolerance 0.5, rotation tolerance 0.3 | Settings | ✅ Settings ▸ Drawing ▸ Snapping: grid and rotation tolerances (defaults 0.5 and 0.3); the grid size follows the paper's grid (14 pt ≈ 0.5 cm on other papers) so the snapping grid matches the printed one | `Kit/Snapping.swift`, `SettingsView` |
| What snaps to the grid | Shapes, spline, selection move/resize, vertical space, image insert, recognized shapes | Same | ✅ shapes, spline knots, selection move/resize (task 9.1), vertical space start, recognized shapes; image insertion is task 9.4's (§11) | `SIV.shapePoint`, `SIV.begin` |
| Grid shown while snapping | No (uses page grid) | — | ✅ (Kakimo extra) draws a light grid | `SIV.drawGrid` |

## 8. Vertical space

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Tool, shortcut | Tools ▸ Vertical Space, Ctrl+Shift+V | Tools menu | ✅ Tools ▸ Vertical Space ⌃⌘V and the toolbar | `ToolCommands`, `Kit/KeyboardShortcuts` |
| Drag down inserts space below the press | Yes, live preview of moved elements | Same | ✅ the elements move with the pointer while dragging, over a shaded band; 🖐 drag down: ink below follows the pointer | `SIV.spaced`, `Kit/VerticalSpace` |
| Drag up removes space | Yes | Same | ✅ elements below move up (they may overlap what is above, as in Xournal++) | `Kit/Document.insertSpace` |
| Ctrl reverses (moves what is above) | Yes | ⌥ | ✅ with ⌥ the elements above the press follow the pointer | `SIV.begin`/`move` (`spaceDrag.above`), `Kit/Document.insertSpace(above:)` |
| Elements moved | Active layer only, every element type (text, images, LaTeX) | Same | ✅ strokes of the active layer, and the page's text boxes, pictures and formulas (Kakimo keeps objects outside layers) | `Kit/Document+Space.swift` |
| Overflow past the page bottom | Elements may go below the page (page not enlarged) | — | ✅ (Kakimo extra, roadmap 4.3) opening space flows what passes the bottom onto the next pages, new pages added; removing or reversed space stays on the page | `Kit/Document+Space.swift` |
| Snaps start to grid | Yes when grid snapping | Same | ✅ | `SIV.begin` (`.verticalSpace`) |
| One undo step | Yes | Same | ✅ (grouped) | `insertSpace` |

## 9. Text tool

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Tool, shortcut | Tools ▸ Text, Ctrl+Shift+T | Tools menu | ✅ Tools menu and toolbar, ⌃⌘T | `ToolCatalog`, `Kit/KeyboardShortcuts` |
| Click on paper creates a text field | Yes, grows with the text, no fixed width | A wrapping box whose width the selection handles change (Keynote, Notes) | ✅ a wrapping box (200 pt, fitted to the page); drag the side handles of its selection to change the width, as in Keynote and Notes | `SIV.newTextBox`, `Kit/Page+Transform.resizeSelection` |
| Click on existing text edits it | Yes | Same | ✅ | `SIV.begin` (`.text`) |
| Escape / click elsewhere ends editing | Yes | Same | ✅ | `TextEditorView.cancelOperation`, `onResign` |
| Empty text removed | Yes | Same | ✅ | `Kit/Page.commitText` |
| Font: family, style, size | Font dialog (Ctrl+Shift+F): any family and style (bold, italic…) and size | Style popover (the Fonts panel is not used: a family picker with Bold and Italic covers the notes use) | ✅ family picker, size stepper, Bold and Italic in the Style popover (also on a selected text box); styles beyond bold and italic come with the family | `App/TextStyleControls.swift` |
| Ctrl+B bold, Ctrl+± size while editing | Yes | ⌘B, ⌘+ ⌘- | ✅ ⌘B, ⌘I, ⌘+, ⌘- while editing (one undo step with the edit) | `TextEditorView.performKeyEquivalent` |
| Alignment left/centre/right | Yes (+ justify) | Same | ✅ left, centre, right and justified | `TextStyleControls`, `Kit/TextBox` |
| Text colour = tool colour | Yes | Same | ✅ colour picker | `TextStyleControls` |
| Word/paragraph select by double/triple click | Yes | Native | ✅ (NSTextView) | `TextEditorView` |
| Standard editing keys, clipboard, undo inside text | Yes | Native | ✅ | `TextEditorView` |
| Text edit is one undo step | Yes | Same | ✅ | `Kit/Page.previewTextBox` |
| Move / resize / delete a text box as an object | Via selection tools | Same | ✅ selectable with every selection tool; move, resize, rotate, delete, copy, arrange | `Kit/Page+Transform` |
| Text is on a layer | Text belongs to the active layer | Same | ⏭ by design: text, pictures and formulas are page-level objects (formulas and pictures under the strokes, text over them) and keep their own order, which Arrange changes within a kind; layers hold ink only | `Kit/Page.textBoxes` |
| Text exports as real text in PDF | Yes | Same | ✅ | `Kit/TextBox`, PDF export |

## 10. LaTeX

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Tool, shortcut | Tools ▸ LaTeX, Ctrl+Shift+X | Tools menu | ✅ Tools menu and toolbar, ⌃⌘X | `ToolCatalog` |
| Click opens editor with live preview | Yes (internal editor, optional external editor) | Sheet | ✅ sheet with live preview, packages, colour, size | `App/FormulaEditor.swift` |
| New formula placed at the click | Its top-left corner at the click point | Same; pushed back inside the page when it would cross an edge | ✅ | `Kit/Document.insertFormula` |
| Click an existing formula edits it | Yes (also double-click with selection) | Same, the formula keeping its top-left corner | ✅ with the Formula tool, or a double click with a selection tool | `SIV.begin`, `SIV.editObject` |
| Formula is an object (move, resize, delete, copy) | Yes, through selection | Same | ✅ selectable: move, resize, rotate, copy, cut, delete, arrange | `Kit/Page+Transform` |
| Settings: template file, generation command, test, editor font/line numbers | Settings ▸ LaTeX | Settings tab | ⏭ not needed on the Mac: pdflatex or tectonic is found automatically and a built-in math renderer takes over without TeX; revisit if the owner asks for a custom command | `Kit/LaTeX.swift` |
| Opens without TeX installed | Needs cached image | Same | ✅ cached PDF | `Kit/PageFormula.swift` |

## 11. Images, screenshot

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Image tool: drag a rectangle, then choose a file; click = natural size | Tools ▸ Image, Ctrl+Shift+I | Insert ▸ Image… (⇧⌘I) + drag and drop | ✅ Image tool (⌃⌘I): drag a rectangle and the picture fills it keeping its shape, or click for natural size; File ▸ Insert Image… (⇧⌘I) too | `SIV.begin`, `Kit/Document.insertImage(fitting:)` |
| Paste image | Yes | ⌘V | ✅ | `DV.paste(into:)` |
| Drag and drop image | Yes | Same | ✅ | `SIV.performDragOperation` |
| Move / resize image | Via selection; corners keep aspect | Shift to unlock | ✅ drag body, corners keep aspect, ⌥ frees it | `SIV.beginImageDrag`, `Kit/PageImage.rect(dragging:)` |
| Delete image | Delete key | ⌫ | ✅ | `SIV.keyDown` |
| Copy/cut image | Yes | ⌘C ⌘X | ✅ ⌘C ⌘X copy and cut pictures with their files, with the rest of the selection | `Kit/Document.clipboard`, `SIV.validateUserInterfaceItem` |
| Rotate image, z-order, mixed with strokes in one selection | Yes | Same | ✅ rotation handle turns pictures with the rest; Arrange reorders pictures, formulas and text within their kind; all can sit in one selection | `Kit/Page+Transform.reorderSelection` |
| Image on a layer | Active layer | Same | ⏭ by design: pictures are page-level, under the strokes, so ink always stays readable over them | `Kit/Page.images` |
| Screenshot of an area | n/a in Xournal++ (plugin QuickScreenshot) | `screencapture -i` | ✅ (in scope, Kakimo extra) | `ImageSource.captureArea` |

## 12. Links

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Link tool creates a link object (text + URL) | Tools ▸ Link, Ctrl+Shift+U; dialog; hover popover; click opens | Edit ▸ Link… (⌘K) on the selected object | ✅ Edit ▸ Link… (⌘K): with a picture or text box selected it sets or clears its link; with nothing selected it adds a text box that opens the address. No hover popover: ⌘-click opens it | `DV.editLink` |
| Open a link | Click with hand/select tool / popover | ⌘-click | ✅ ⌘-click or Hand tool | `SIV.begin` (`objectLink`) |
| Links survive PDF export | Yes | Same | ✅ | `Kit/ObjectLink`, PDF export |

## 13. Hand tool, laser pointer

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Hand tool drags the view | Tools ▸ Hand (Ctrl+Shift+A); middle mouse = hand by default | Space-bar hold = hand (Mac drawing apps) | ✅ Dragging with the Hand tool pans the view; a click that does not move follows the link under it. Space is not taken: it scrolls a screen, as everywhere on the Mac | `SIV.begin` (`.hand`) |
| Middle button scrolls | Default mapping | Same | ✅ the mouse's middle button is the Hand by default; "Hand" can be assigned to any button in Settings > Input | `Kit/InputSettings.defaultAssignment` |
| Laser pointer pen / highlighter variants | Two tools, own colour and 5 sizes, fade-out delay setting (500 ms) | Same | ✅ one Laser Pointer tool with a pen or highlighter variant, its own color per variant, five sizes and a fade-out time (default 0.5 s), in Settings > Drawing | `Kit/LaserSettings.swift` |

## 14. Undo / redo

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Undo / Redo shortcuts | Ctrl+Z, Ctrl+Shift+Z / Ctrl+Y | ⌘Z, ⇧⌘Z | ✅ (NSDocument undo manager) | `Kit/Document.undoManager` |
| Granularity: stroke, erase gesture, transform, text edit, page op, layer op | One step each | Same; action names in the menu ("Undo Move") | ✅ named steps | `Kit/Page.record`, `Kit/Document.record` |
| Unlimited | Yes | Same | ✅ | — |
| Undo selects the restored objects | Restores; selection kept for some actions | — | ✅ undo and redo of a move, transform, cut, paste or arrange select again what was selected before the edit, strokes and objects together | `Kit/Page.recordContents` |

## 15. Pages

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| New Page Before | Journal menu | Page menu, thumbnail context menu | ✅ | `DV.insertPage`, `Kit/Document.insertPage` |
| New Page After (current) | Ctrl+D | Page ▸ New Page (⇧⌘N), inserted after the current page | ✅ | `DV.insertPage` |
| New Page at End | Journal menu | Page menu | ✅ | `DV.pageActions.addAtEnd` |
| Auto-add empty last page | Setting: when scrolling past / drawing on the last page | Settings ▸ General ▸ Add a page when drawing on the last one | ✅ a stroke on the last page appends an empty page; the view stays | `DV.addPageAfterDrawingOnLast` |
| Duplicate page | Yes | Page menu | ✅ | `Kit/Document.duplicatePage` |
| Delete page | Ctrl+Shift+Delete, undoable | ⇧⌘⌫ | ✅ Page ▸ Delete Page (⇧⌘⌫), thumbnail context menu; undoable; refused on the last page | `DV.pageActions.delete` |
| Move page up/down | Journal menu, sidebar buttons | ⌥⌘↑ / ⌥⌘↓ | ✅ | `KakimoApp` Page menu |
| Reorder by drag in thumbnails | Yes | Same | ✅ | `App/ThumbnailsSidebar.swift` `.onMove` |
| Thumbnail context menu (insert before/after, duplicate, move, delete) | Yes (`ui/sidebar.ui`) | Right-click menu | ✅ | `ThumbnailsSidebar` |
| Paper format dialog | Presets (A3/A4/A5/Letter/Legal/custom), width/height in units, orientation | Page ▸ Custom Page Size… (width, height, mm/cm/in/pt) | ✅ presets, Rotate Page and the custom sheet | `App/PaperDialogs.swift`, `Kit/PageSize.init(width:height:unit:)` |
| Paper colour | Colour chooser, any colour | Page ▸ Custom Paper Color… (colour well) | ✅ five presets and any colour | `App/PaperDialogs.swift` |
| Backgrounds | Plain, lined, ruled (lined+margin), graph, dotted, isometric dotted, isometric graph (+ PDF) | Same | ✅ plain, ruled, ruled+margin, grid, dots, isometric graph (`isometric`), isometric dots (`isometricDots`, format 8) | `Kit/PageBackground.Style` |
| Apply background to all pages | "Apply to current page" / "Apply to all pages" | Same | ✅ Page ▸ Apply Paper to All Pages, one undo step | `Kit/Document.setBackgroundOnAllPages` |
| Page template (settings for new pages), save/load template | Configure Page Template dialog | Templates submenu | ✅ save page setup, apply, new document from template, default for new pages | `App/TemplateCommands.swift`, `Kit/PageTemplateStore.swift` |
| Append new PDF pages | Journal ▸ Append New PDF Pages | Page ▸ Append PDF Pages… | ✅ asks for a PDF and adds its pages at the end, each sized like its PDF page, as one undo step | `Document.appendPDF`, `DocumentExport.appendPDF` |
| Page changes undoable | Yes | Same | ✅ | `Kit/Page.recordSetting` |

## 16. Layers

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Add layer above active | Ctrl+L | Layer menu, panel button | ✅ ⌥⌘L (⌘L belongs to macOS text fields) | `Kit/Page.addLayer`, `App/LayerCommands.swift` |
| Add layer below active | Journal menu | Same | ✅ Layer ▸ Add Layer Below | `Kit/Page.addLayer(below:)` |
| Delete layer | Ctrl+Shift+L, sidebar button | Panel − button, ⌫ in panel | ✅ ⌥⇧⌘L, panel button, ⌫ and context menu; the last layer stays | `Kit/Page.removeLayer` |
| Merge down | Ctrl+M | Panel + context menu | ✅ panel button and context menu (no shortcut) | `Kit/Page.mergeLayerDown` |
| Rename | Ctrl+R, dialog | Double-click name | ✅ double-click / context menu | `LayersPanel.beginRename` |
| Duplicate (copy) layer | Sidebar Duplicate | Context menu | ✅ menu, panel button and context menu | `Kit/Page.duplicateLayer` |
| Move layer up/down | Sidebar buttons | Buttons and menu | ✅ panel buttons, context menu and Layer menu (no drag in the list) | `Kit/Page.moveLayer` |
| Show/hide a layer | Checkbox in layer combo/sidebar | Eye button | ✅ undoable | `LayersPanel.row` |
| Show all / hide all | Toolbar layer menu | Layer menu | ✅ one undo step | `Kit/Page.setAllLayersVisible` |
| Background pseudo-layer (hide paper/PDF) | Layer 0 "Background" can be hidden | Same | ✅ the Layers panel's Background row and Page > Show Background hide paper and PDF, saved as `hidden` (format 8), honored by screen, thumbnails and exports | `Kit/PageBackground.isHidden` |
| Active layer = where new strokes go | Yes; drawing on a hidden layer | Same | ✅; drawing re-shows the hidden active layer | `Kit/Page.add(_ stroke:)` |
| Next/previous/top layer navigation | Shift+PgUp/PgDn, menu | Menu + shortcuts | ✅ Layer ▸ Next (⌥⌘]), Previous (⌥⌘[), Top | `Kit/Page.activateLayer` |
| Layer selector in toolbar | Combo with page's layers | — | ✅ as an Active Layer picker in the Layer menu plus the layers panel, not a toolbar combo | `LayerCommands` |
| Layer preview / layer-stack preview sidebar | Sidebar tabs | — | ⏭ list of names only: Xournal++'s layer previews are not in `Projet.md`'s scope | `LayersPanel` |
| Layers are per page | Yes | Same | ✅ | `Kit/Page.layers` |

## 17. PDF

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Open / annotate a PDF | File ▸ Annotate PDF | File ▸ Open a PDF | ✅ opens as a new Kakimo document with the PDF attached | `App/KakimoDocument.swift` |
| Outline sidebar | Sidebar tab | Sidebar | ✅ | `App/PDFSidebar.swift` |
| Follow internal/external links | Link popover / click | ⌘-click or Hand | ✅ | `SIV.begin`, `Kit/PDFNavigation.links` |
| Search | Ctrl+F search bar, next/previous, highlights | ⌘F, ⌘G / ⇧⌘G | ✅ ⌘F opens sidebar search with results list and highlights; Return, ⌘G and ⇧⌘G (Edit ▸ Find Next / Find Previous) cycle through results, wrapping around | `DV.navigationActions`, `DV.stepHit`, `PDFSidebar.search` |
| Select text linear | Ctrl+Shift+W tool | Tool | ✅ "Select Text" (linear) | `Kit/PDFText.select` |
| Select text in rectangle | Ctrl+Shift+Y tool | Tool or ⌥-drag | ✅ ⌥-drag with Select Text, or the rectangle switch of the floating toolbox for every drag | `Kit/PDFText.select(rectangle:)`, `SIV.mouseDragged` |
| Double/triple click selects word/line | Yes | Same | ✅ double click picks the word, triple click the line 🖐 double-click a word with Select Text: it is selected | `Kit/PDFText.select(at:unit:)`, `SIV.begin` |
| Floating toolbox after selection: Copy, Highlight, Underline, Strikethrough, change selection type | Yes | Popover or Edit menu | ✅ a floating bar at the bottom of the window while text is selected (copy, highlight, underline, strike through, reading order / rectangle); the Edit menu has the same commands and ⌘C copies the selected text | `DV.TextSelectionBar`, `DV.textActions` |
| Highlight colour/opacity | Uses current highlighter colour, marker-opacity setting, creates strokes | Same | ✅ marks are strokes in the highlighter's current colour and opacity, one per line, as thick as the line; underline and strike through use the pen's style | `Kit/TextMarkup`, `Page.add(_:[Stroke])` |
| Remove a highlight | Erase it like a stroke | Select + ⌫ | ✅ new marks are strokes: erase, select and delete them; highlights saved by older versions stay fixed annotations of their page | `Kit/TextMarkup` |
| PDF stored with the document | Linked file path (or attached) | Attached in package | ✅ | `Kit/DocumentFormat` |

## 18. View

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Zoom in / out | Ctrl++ / Ctrl+- (step setting 10 %) | ⌘+ / ⌘- | ✅ ×1.25 steps, 25–400 % | `Kit/Zoom.swift` |
| Normal size 100 % | View ▸ Normal Size | ⌘0 Actual Size | ✅ (real size when calibrated) | `DV.zoomActions.actualSize` |
| Zoom to fit | Fits page **width** | ⌘9 fits the page; View ▸ Fit Width fits the width | ✅ both, measured on the current row | `Kit/Zoom.fit`, `Zoom.fitWidth`, `DV.fitToWidth` |
| Ctrl+scroll zoom | Yes (speed setting) | ⌘-scroll | ✅ 🖐 ⌘+wheel over the page: it zooms under the pointer, plain scroll still scrolls | `Kit/Zoom.scrolled`, `App/ZoomGestures.swift` |
| Pinch zoom anchored under fingers | Yes (touch) | Trackpad pinch | ✅ 🖐 pinch over a corner: that spot should stay under the fingers | `DV.scroller` MagnifyGesture |
| Smart zoom (double-tap two fingers) | n/a | macOS convention | ✅ 🖐 double-tap with two fingers: toggles width fit and real size under the pointer | `DV.smartZoom`, `App/ZoomGestures.swift` |
| Zoom slider / percentage in toolbar | Zoom slider item | Zoom field/menu in toolbar | ✅ the percentage in the page indicator is a menu of presets, Fit Width and Fit Page | `DV.pageIndicator` |
| Default zoom / fit on load settings | Settings | Settings ▸ Display | ✅ "Open Documents at": Actual Size, Fit Width or Fit Page | `App/DisplaySettings.swift`, `DV.applyOpeningZoom` |
| Pair pages (+ first page offset) | View ▸ Pair Pages, offset setting | Same | ✅ pairs, with "Cover Page Alone" (first-page offset) | `Kit/PageArrangement` |
| Horizontal layout, right-to-left, bottom-to-top | View ▸ Layout | Same | ✅ horizontal strip, Right to Left, Bottom to Top | `Kit/PageArrangement`, `App/LayoutCommands.swift` |
| Columns / rows 1–8 | Cols/Rows submenu | Same | ✅ 2–6 columns and 2–6 rows (one is the single column) | `PageLayout.columns`, `.rows` |
| Presentation mode | F5: hides chrome, single column of pages, arrows navigate, any tool usable | Start Presentation (⌥⌘P), full screen | ✅ one page at a time, as Keynote does, fitted on black; laser at the start, any tool through the Tools menu and shortcuts; keys → ← Space PgUp/PgDn Home End Esc | `DV.presentation`, `App/Presentation.swift` |
| Full screen | F11 | ⌃⌘F, green button | ✅ (system) | system |
| Show/hide toolbar / sidebar / menubar | F9 / F12 / F10 | View ▸ Hide Toolbar, sidebar toggles | ✅ toolbar (system), thumbnails toggle ⌥⌘2, outline toggle; menubar n/a | `KakimoApp`, `DV` |
| Dark mode of the app | Theme variant setting | System appearance | ✅ | system |
| Night mode / recolour pages | "Recolor drawing area" with dark/light colours | Toggle; Settings ▸ General ▸ Night Mode Colors | ✅ inversion (⌥⌘N) with chosen paper and ink colours, sidebar previews too | `DV` NightMode |
| Real-scale calibration | DPI calibration with ruler (Settings) | Settings ▸ Display | ✅ + ruler at Actual Size | `App/DisplaySettings.swift` |
| Current-page border colour, background between pages, page shadow | Settings | — | ✅ shadow; colours not configurable (fine) | `DV.PageView` |
| Scroll beyond page edges | "Unlimited scrolling" / extra space settings | Settings ▸ General ▸ Extra Space Around Pages | ✅ 0–2000 pt of extra scroll room on every side | `DV.scroller` |

## 19. Navigation

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Current page follows scrolling | Page under the viewport centre becomes current (spinner, sidebar highlight) | Same | ✅ the page under the middle of the window becomes current while scrolling (not for a document shorter than the window); 🖐 scroll a long document, the "Page x of y" badge and the thumbnail highlight follow | `DV.followScroll`, `Kit/PageNavigation.page` |
| Next / previous page | Ctrl+PgDn / Ctrl+PgUp, PgDn/PgUp keys | Go ▸ Next/Previous Page, ⌥↓/⌥↑ or PgDn/PgUp | ✅ Go ▸ Next/Previous Page (⌃⌘↓/↑); PgDn/PgUp scroll by screen through the scroll view, 🖐 press PgDn with focus on the canvas | `KakimoApp` Go menu |
| First / last page | Ctrl+Home / Ctrl+End, Home/End keys | Go menu, Home/End | ✅ Go ▸ First/Last Page (⇧⌃⌘↑/↓) | `KakimoApp` Go menu |
| Go to page | Ctrl+G dialog | Go ▸ Go to Page… (⌥⌘G) | ✅ | `DV.askForPage` |
| Next / previous annotated page | Ctrl+Shift+PgDn/PgUp | Go menu | ✅ Go ▸ Next/Previous Annotated Page (⌥⌃⌘↓/↑): the nearest page with strokes, text, pictures or formulas | `Kit/PageNavigation.annotatedPage` |
| Jump back / forward | Alt+Left / Alt+Right | ⌘[ / ⌘] | ✅ | `ShortcutCommand.back`, `.forward` |
| Arrow keys scroll, Shift+arrows by page, Space/Shift+Space by screen | Yes (also h/j/k/l) | Same | ✅ with no selection, the arrows, PgUp/PgDn, Space and ⇧Space go on to the scroll view; H/J/K/L scroll like the arrows and ⇧↑/⇧↓ show the previous/next page (with a selection, the arrows nudge it, §2); 🖐 click a blank spot of the canvas, press J, K, Space, ⇧↓ | `SIV.handleScrollKey`, `KakimoTests/NavigationKeyTests` |
| Page number shown | Toolbar page spinner "x / y" | Status in toolbar or window subtitle | ✅ number under each page and a "Page x of y" badge over the canvas | `DV.pageIndicator` |

## 20. Files

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| New, Open, Save, Save As | Ctrl+N/O/S, Ctrl+Shift+S | ⌘N ⌘O ⌘S ⇧⌘S (Duplicate/Rename/Move To) | ✅ (DocumentGroup) | `KakimoApp` |
| Recent documents | File ▸ Recent | File ▸ Open Recent | ✅ | system |
| Autosave | Every N minutes to a backup file (setting) | Autosave in place, versions | ✅ | `KakimoDocument` |
| Crash recovery | Recovery of autosave file on next launch | NSDocument restore | ✅ 🖐 kill the app mid-edit, relaunch: document reopens with the edits | `KakimoDocument` |
| Autoload last document on start | Setting | Settings ▸ General ▸ Reopen the last document at launch | ✅ opens the most recent document when only an untitled one is open | `App/KakimoApp.swift` AppDelegate |
| Default save / export names | Placeholders setting | Document name | ✅ the sheet proposes the document's name | `App/DocumentExport.documentName` |
| Export as PDF | File ▸ Export as PDF + dialog | ⇧⌘E | ✅ all pages, vector, text selectable | `DocumentExport.savePDF` |
| Export dialog: page range (all / current / 1-3,5) | Yes | Save panel accessory | ✅ pages such as `1-3,5`, blank for all | `ExportOptions.parsePageRange`, `ExportAccessory` |
| Export PNG: DPI or width/height | Yes | Accessory | ✅ dpi field, 1 to 2400 | `ExportOptions.dpi`, `ImageExporter.png` |
| Export background: none / no ruling / all | Yes | Accessory | ✅ paper and PDF, no ruling, or none (transparent PNG) | `ExportBackground`, `PaperExport` |
| Export layers progressively (PDF for presentations) | Yes | Accessory | ✅ one PDF page per layer step, each adding a layer | `ExportOptions.progressiveLayers`, `PDFExporter` |
| Export layer by layer (images) | Per-layer range | Checkbox | ✅ "Each layer on its own" and "Layers progressively" (cumulative) | `ImageExporter.images` |
| SVG export | Yes, with text and images | Same | ✅ strokes as paths, text as `<text>`, pictures and formulas as one embedded picture | `Kit/ImageExport.svg` |
| Export via sheet attached to window | GTK dialog | Sheet on the window (HIG) | ✅ `beginSheetModal` on the key window | `DocumentExport.run` |
| Print | Ctrl+P | ⌘P, system print panel | ✅ | `DocumentExport.printDocument` |
| Command line export | `-p` PDF, `-i` image, `--export-range`, `--export-png-dpi`, `--export-layers-progressively`, `--export-no-background/ruling` | `kakimo export` | ✅ `--pdf`, `--png`, `--svg`, `--range`, `--png-dpi`, `--layers-progressively`, `--no-background`, `--no-ruling` | `Kit/CommandLineTool.swift` |

## 21. Input

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Palm rejection | Hand recognition (disable touch while pen near, timeout) | Ignore mouse/trackpad while pen in proximity | ✅ 🖐 rest the palm on a trackpad while the pen hovers: no ink | `Kit/InputSettings.rejects` |
| Stylus button 1 / 2 mapping | Any tool, with colour/size/eraser type/drawing type overrides | Settings ▸ Input | ✅ choices: Selected tool, Pen, Highlighter, Whiteout, Eraser, Stroke Eraser, Laser, Select Rectangle, Text, Hand, Do Nothing (colour, size and drawing-type overrides stay with the toolbar) | `App/SettingsView.swift`, `Kit/ToolAssignment` |
| Eraser end mapping | Same | Same | ✅ | same |
| Mouse buttons left/middle/right/4/5 mapping | All five, any tool (middle = Hand by default) | Same | ✅ right, middle, 4 and 5, same choices; middle defaults to Hand | `Kit/InputButton` |
| Ignore first N stylus events (artifact workaround) | Setting | Settings ▸ Input ▸ Pen Workaround | ✅ 0 to 10 drag events dropped after a pen touches down | `Kit/InputSettings.ignoredLeadingEvents`, `SIV.move` |
| Trackpad two-finger scroll | GTK scroll | Native | ✅ | `DV.scroller` |
| Pen works in a background window on first click | — | acceptsFirstMouse | ✅ | `SIV.acceptsFirstMouse` |
| Device test area / device list | Settings | — | ⏭ debug overlay in DEBUG builds only; a device test area is a Linux/GTK diagnostic with no Mac need (the system reports tablets) | `App/InputDebugOverlay.swift` |

## 22. Customisation

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Customise toolbars (drag items, several toolbars, presets) | Toolbars ▸ Manage / Customize | Standard View ▸ Customize Toolbar… (NSToolbar palette) | ⏭ custom sheet: show/hide and reorder 13 controls, kept instead of the NSToolbar palette (the toolbar mixes SwiftUI controls the palette cannot move) | `App/ToolbarCustomization.swift` |
| Floating toolbox | Appears at the pointer when a button mapped to "floating toolbox" is pressed / on tap | Palette | ⏭ permanent movable palette with 7 tools, placement saved; a pointer-following toolbox does not fit a stylus-on-Mac flow | `FloatingToolbox` |
| Editable keyboard shortcuts | Via GTK accels (limited) | Settings ▸ Shortcuts | ✅ 23 commands editable with conflict detection (tool shortcuts are task 9.11) | `Kit/KeyboardShortcuts.swift` |
| Plugins | Lua: menu entries, toolbar buttons, shortcuts, API to document/tools; Plugin Manager enable/disable | JavaScript plugins menu | ⏭ JS plugins add menu commands; toolbar buttons, per-plugin shortcuts and a manager are out of the Mac plugin scope (`docs/plugins.md`) | `Kit/Plugins/PluginHost.swift`, `App/PluginCommands.swift` |
| Languages | Many | English, French | ✅ (scope) | `Localizable.xcstrings` |
| Settings saved | Yes | UserDefaults | ✅ input, drawing, tool styles, shortcuts, toolbar, display, palette, general (reopen last document, auto-add page, extra scroll, night colours), snapping toggles, page layout; zoom opens at the Display setting | `*Store.swift` |

## 23. Menus (complete Xournal++ list → Kakimo)

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| File: New, Open, Recent, Annotate PDF, Save, Save As, Export as PDF, Export as… (Ctrl+E), Print, Quit | All | Standard File menu | ✅ all; Xournal++'s single Export As… dialog is three Mac-style items (Export as PDF ⇧⌘E, as PNG, as SVG), each with its own options sheet | `KakimoApp` |
| Edit: Undo, Redo, Cut, Copy, Paste, Select All, Find, Delete | All | Standard Edit menu | ✅ Cut, Select All and Delete act on strokes and every object (task 9.1), validated by the selection | `SIV` responders |
| Edit: Arrange Selection (4), Move Selection Layer Up/Down | Yes | Arrange menu | ✅ Arrange ▸ Bring to Front…Send to Back, Move to Layer Above/Below | `ArrangeCommands` |
| Edit: Rotation Snapping, Grid Snapping (toggles) | Yes | Edit or View menu toggles | ✅ Tools ▸ Snap to Grid and Snap to 15° Angles | `ToolCommands` |
| Edit: Preferences | Yes | Kakimo ▸ Settings… ⌘, | ✅ | `SettingsView` |
| View: Toolbars ▸ Manage/Customize | Yes | View ▸ Customize Toolbar… | ✅ | `KakimoApp` |
| View: Pair Pages, Presentation (F5), Fullscreen (F11), Show Toolbars/Menubar/Sidebar | Yes | View menu | ✅ (except menubar n/a) | `KakimoApp` |
| View: Layout (H/V, LTR/RTL, TTB/BTT), Cols/Rows 1–8 | Yes | View ▸ Page Layout | ✅ see §18 (task 9.8) | `LayoutCommands` |
| View: Zoom In/Out, Normal Size, Zoom to Fit | Yes | View | ✅ | `KakimoApp` |
| Navigation: First, Previous, Jump Back, Go to Page, Jump Forward, Next, Last; Previous/Next/Top Layer; Next/Previous Annotated Page | Yes | Go menu | ✅ Go menu (pages, Back/Forward, annotated pages, task 9.5); layer steps in the Layer menu | `KakimoApp` Go menu, `LayerCommands` |
| Journal: New Page Before/After/at End, Duplicate, Move Up/Down, Append PDF Pages, Configure Page Template, Delete Page | Yes | Page menu | ✅ see §15 | `KakimoApp` Page menu |
| Journal: Add Layer above/below, Delete Layer, Merge Layer Down, Rename Layer | Yes | Layer menu (or in Page menu) | ✅ Layer menu: Add Layer, Add Layer Below, Delete, Duplicate, Move, Merge Layer Down, Rename Layer… (a sheet), Show/Hide All, Next/Previous/Top | `LayerCommands` |
| Journal: Paper Format, Paper Colour, Paper Background | Yes | Page menu | ✅ see §15 (custom size and colour as sheets) | `PaperCommands` |
| Tools: Pen, Eraser, Select Linear Text, Select Text in Rectangle, Highlighter, Text, Link, LaTeX, Image, Default Tool, Drawing Type ▸ 8 types, Select Rectangle/Region/Multi-Layer ×2/Object, Vertical Space, Hand, Setsquare, Compass | Yes, each with a shortcut | Tools menu with shortcuts | ✅ Tools menu, each tool checked when selected and with its editable shortcut (Shapes and Geometry submenus); selections are always multi-layer | `ToolCommands` |
| Tools: Pen Options (5 sizes, 4 line styles, Fill, Fill opacity), Eraser Options (5 sizes, 3 types), Highlighter Options (5 sizes, Fill, opacity), PDF marker opacity, Text Font… | Yes | Format menu / Style popover | ✅ Tools ▸ Size (the five presets of the pen, highlighter, whiteout or eraser) and Tools ▸ Line Style (pen, also restyles the selection); fill, opacity and font stay in the Style popover; eraser types are the two eraser tools | `ToolCommands`, `StyleControls` |
| Plugin menu | Plugin Manager + plugin entries | Plugins menu | ✅ entries + Reload + Show Folder; the Lua-style manager is ⏭ by decision (PR #77) | `PluginCommands` |
| Help: Help, About | Yes | Help menu, About Kakimo | ✅ About (system); Help ▸ Keyboard Shortcuts opens the Shortcuts pane of Settings, with the menu search field | `HelpCommands` |

## 24. Default shortcuts (Xournal++ → Kakimo)

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| New / Open / Save / Save As / Print / Quit | Ctrl+N/O/S, Ctrl+Shift+S, Ctrl+P, Ctrl+Q | ⌘N ⌘O ⌘S ⇧⌘S ⌘P ⌘Q | ✅ | system |
| Export As | Ctrl+E | ⇧⌘E (Export as PDF) | ✅ | `ShortcutCommand.exportPDF` |
| Undo / Redo | Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y | ⌘Z ⇧⌘Z | ✅ | system |
| Cut / Copy / Paste / Select All / Delete | Ctrl+X/C/V/A, Delete | ⌘X ⌘C ⌘V ⌘A ⌫ | ✅ for strokes and objects (task 9.1) | `SIV` |
| Find | Ctrl+F | ⌘F, ⌘G next | ✅ ⌘F, ⌘G and ⇧⌘G (task 9.7) | `KakimoApp` |
| Zoom in/out | Ctrl+= / Ctrl+- | ⌘+ ⌘- ⌘0 ⌘9 | ✅ | `ShortcutCommand` |
| Presentation / Fullscreen | F5 / F11 | ⌥⌘P / ⌃⌘F | ✅ | `ShortcutCommand.presentation` |
| Pages: new after, delete, first/last/prev/next, go to | Ctrl+D, Ctrl+Shift+Del, Ctrl+Home/End/PgUp/PgDn, Ctrl+G | ⇧⌘N, ⌘⌫, Home/End/PgUp/PgDn, ⌥⌘G | ✅ ⇧⌘N after the current page, ⇧⌘⌫, ⌃⌘↑/↓, ⇧⌃⌘↑/↓, ⌥⌘G (all editable) | `ShortcutCommand` |
| Layers: new, delete, merge, rename, prev/next | Ctrl+L, Ctrl+Shift+L, Ctrl+M, Ctrl+R, Shift+PgDn/PgUp | ⇧⌘L etc. | ✅ ⌥⌘L, ⌥⇧⌘L, ⌥⇧⌘M (⌥⌘M is Minimize All), ⌥⌘R, ⌥⌘] / ⌥⌘[ | `ShortcutCommand` |
| Tools: Ctrl+Shift+P/E/H/T/U/X/I/D/R/G/O/V/A/W/Y, Ctrl+1…8 drawing types | Yes | Single-letter keys on the canvas or ⌃⌘letter, ⌘1…⌘8 | ✅ ⌃⌘ and Xournal++'s letter, ⌘1…⌘8 for the drawing types, ⌃⌘0 Default Tool | `ShortcutCommand` |
| Text font | Ctrl+Shift+F | ⌘T Fonts panel | ✅ Style popover (font, size, Bold, Italic) | `App/TextStyleControls.swift` |
| Number keys = palette colours | 1–0 | Same | ✅ with a drawing tool (task 9.10) | `SIV.keyDown` |
| Selection nudge / Escape | Arrows, Alt/Shift; Esc | Same, ⌥/⇧ | ✅ (task 9.1) | `SIV.keyDown` |
| Navigation keys | PgUp/PgDn page, Home/End, arrows/hjkl scroll, Space | Same | ✅ see §19 | `SIV.handleScrollKey` |
| Jump back / forward | Alt+Left / Alt+Right | ⌘[ / ⌘] | ✅ | `ShortcutCommand.back`, `.forward` |

## 25. Status bar, sidebar, cursors

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Page spinner "x of y" | Toolbar item | Toolbar or bottom bar | ✅ "Page x of y" badge over the canvas, and Go ▸ Go to Page… (⌥⌘G) to type a number | `DV.pageIndicator` |
| Zoom readout / slider | Toolbar item | Toolbar | ✅ the zoom percentage next to the page badge, a menu of preset zooms | `DV.pageIndicator` |
| Layer combo | Toolbar item | Inspector | ✅ Layers inspector, and Layer ▸ Active Layer picker | `LayersPanel`, `LayerCommands` |
| Sidebar: page previews, outline, layer previews, on the left or right (setting) | Yes | Left sidebar | ✅ thumbnails and outline/search sidebars, on the left or right by Settings ▸ Display ▸ Sidebar Position; layers in the inspector; 🖐 set Right and open Thumbnails | `DV.sidebarEdge` |
| Sidebar previews update after edits | Yes | Same | ✅ 🖐 draw on page 1: its thumbnail updates | `PageThumbnail` |
| Current page highlighted in thumbnails | Follows scrolling | Same | ✅ follows scrolling (task 9.5) | `ThumbnailsSidebar` |
| Tool cursors (pen dot, eraser circle, hand, resize arrows, rotate) | Yes | NSCursor per tool | ✅ dot in the pen colour, eraser circle (task 9.2), open hand, I-beam for text, up/down arrows for vertical space, crosshair for rectangle/lasso/image/formula, resize arrows on handles; 🖐 switch tools over the page | `SIV.resetCursorRects` |

## 26. Accessibility and Mac conventions (Kakimo-side checks)

| Behaviour | Xournal++ | Mac adaptation | Kakimo status | Where |
|---|---|---|---|---|
| Edit menu items validated | n/a | Disabled when nothing to act on | ✅ copy/paste validated | `SIV.validateUserInterfaceItem` |
| Errors in sheets attached to the window | n/a | HIG | ✅ alerts and dialogs (export and print errors, templates, links, Go to Page, paper colour and size, Rename Layer, plugins) are sheets on the window; app-modal only with no window | `App/WindowAlert.swift` |
| VoiceOver labels on tools | n/a | HIG | ✅ labels on toolbar/toolbox controls; canvas is one "Page" element | `DV`, `ToolbarCustomization` |
| Keyboard-only use of tools | n/a | HIG | ✅ Tools menu and shortcuts for every tool, sizes and line styles in the menu, scrolling and paging keys | `ToolCommands`, `SIV.keyDown` |

---

## Counts

296 behaviours (one status per row; a row with two statuses is counted by the first):

| Status | Count |
|---|---|
| ✅ same | 284 |
| 🟡 partial / different | 0 |
| ❌ missing | 0 |
| ⏭ out of scope or handed to another task | 11 |
| 🖐 hand test needed | 1 row whose status is 🖐 only, plus the 🖐 checks attached to other rows |

## The 15 most important gaps (priority order)

1. ✅ *(done by #66 and task 9.1)* **Delete selected strokes** (⌫/⌦, Edit ▸ Delete, Cut ⌘X): impossible today; Delete only removes a picture. Add `Page.deleteSelection()` and `delete(_:)`/`cut(_:)` responders. (`SIV.keyDown`, `Kit/Page+Transform`)
2. ✅ *(done)* **Move by dragging anywhere inside the selection box**, not only on the ink; today a drag on blank paper inside the box starts a new selection. (`SIV.grip`)
3. ✅ *(done by #66)* **Selection holds every object type** (text boxes, images, LaTeX formulas together with strokes): move, resize, delete, copy, z-order. Text and formulas cannot be moved at all today. (`Kit/Page.selection`, `HitTesting`)
4. ✅ *(done by tasks 9.10 and 9.11)* **Tools menu with keyboard shortcuts** for every tool and drawing type (and number keys for palette colours); today tools are reachable only with the mouse in the toolbar.
5. **Hand tool that scrolls the view** (and middle button / Space-hold = hand); today Hand only follows links.
6. **Current page follows scrolling**, plus Go menu: next/previous/first/last page, Go to Page, Forward, PgUp/PgDn/Home/End keys, and a "Page x of y" indicator.
7. ✅ *(done by #66 and task 9.1)* **Selection keyboard**: Escape deselects, arrows nudge (⌥ small, ⇧ large), ⌘A Select All on the active layer.
8. ✅ *(done by task 9.1; line-width scaling handed to 9.10, mirroring out of scope)* **Resize semantics**: corners keep the aspect ratio (Shift to free), optional line-width scaling, grid snapping on move/resize, rotation snapping honouring the toggle, mirroring, resize/rotate cursors.
9. **Layer commands**: delete, add below, duplicate, move up/down (drag), show/hide all, next/previous layer, Background pseudo-layer, Layer menu items with shortcuts.
10. **Page insertion where the user is**: New Page After/Before the current page (today always at the end), thumbnail context menu, auto-append an empty page at the end.
11. ✅ *(done by task 9.3)* **Shape modifiers**: Shift = square/circle/15°, ⌥ = from centre, shapes with the highlighter; spline tangent drag, Escape/Backspace; recognizer triangles/arrows/multi-stroke polygons.
12. **Tool size presets and eraser size**: 5 Xournal++ thickness presets for pen/highlighter/eraser; eraser radius is fixed at 6 pt with no UI; eraser circle and pen cursors.
13. **Export dialog options**: page range, PNG resolution, background none/no ruling, progressive layers; PDF default file name = document name; SVG with text and images.
14. **PDF text tools** (done in 9.7): rectangle text selection, double/triple click, ⌘C on selected text, underline/strikethrough, highlight in the current colour and removable (select/erase).
15. **Settings that Xournal++ users rely on**: pressure on/off, minimum pressure and multiplier, stroke stabilizer, configurable default tool, palette editing, tool styles and snapping toggles remembered across launches.
