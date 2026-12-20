# Kakimo file format

Format version: **8**.

A Kakimo document is a package: a folder with the `.kakimo` extension that macOS shows as a single file. It holds the document as one JSON file and its attachments as plain files, so it can be read without Kakimo and diffs reasonably under version control.

`KakimoKit` implements this specification in `Sources/KakimoKit/DocumentFormat.swift`: `Document.fileWrapper()` writes a package, `Document(fileWrapper:)` reads one.

## Package layout

```
Notes.kakimo/
  document.json      the document: pages, layers, strokes
  attachments/       files the document uses, such as a background PDF or images
    background.pdf
    image 1.png
```

- `document.json` is required.
- `attachments/` is written only when the document has attachments. Each attachment is a regular file directly inside it; its file name is the name elements use to refer to it. Names are a single path component without `/`, `:` or NUL, and do not start with a period. Readers skip files whose name starts with a period (Finder adds `.DS_Store` to packages a user browses) and refuse subfolders.
- Readers ignore any other entry of the package.

## `document.json`

UTF-8 JSON. Writers sort object keys and add no whitespace, so saving the same document twice gives the same bytes.

### Document

| Key | Type | Description |
|---|---|---|
| `format` | string | Always `"kakimo"`. A file without it is not a Kakimo document. |
| `version` | integer | The format version that wrote the file, at least 1. |
| `pages` | array of [pages](#page) | The pages in reading order. At least one. |

### Page

| Key | Type | Description |
|---|---|---|
| `width` | number | Page width, in PostScript points (1/72 inch). Finite and positive. |
| `height` | number | Page height, in points. Finite and positive. |
| `layers` | array of [layers](#layer) | The layers from bottom to top. At least one; their `id`s are distinct. |
| `activeLayer` | string (UUID) | The `id` of the layer new strokes go to. If no layer has this `id`, readers use the top layer. |
| `background` | [background](#background) | The paper under the layers. Required from version 2; a version 1 page has none and opens on plain white paper. |
| `pdf` | [PDF page](#pdf-page) | Optional, from version 3. The page of an attached PDF drawn as the paper, under the layers. |
| `highlights` | array of [highlights](#highlight) | Optional, from version 4. Highlights over the page's text, drawn over the paper and under the layers. |
| `texts` | array of [text boxes](#text-box) | Optional, from version 6. Text boxes, drawn over all layers in array order. |
| `images` | array of [images](#image) | Optional, from version 6. Pictures on the page, bottom first, drawn over the paper and the highlights and under the layers. |
| `latex` | array of [formulas](#formula) | Optional, from version 6. LaTeX formulas, bottom first, drawn right after the images and under the layers. |

### PDF page

| Key | Type | Description |
|---|---|---|
| `attachment` | string | The file name of the PDF in `attachments/`. A valid attachment name. |
| `page` | integer | The page's position in that PDF, starting at 0. Not negative. |

A page with a `pdf` is drawn on white paper, then the PDF page fitted into the page area, then the strokes; its `background` pattern is not drawn. A reader that finds the attachment missing or the page out of range draws the page on its `background` alone and keeps the reference, so no data is lost on save. `width` and `height` stay what the writer chose, normally the PDF page's crop box, turned by its rotation.

### Image

| Key | Type | Description |
|---|---|---|
| `id` | string | A UUID. |
| `attachment` | string | The file name of the picture in `attachments/`, kept byte for byte as inserted (PNG, JPEG, HEIC...). A valid attachment name. |
| `rect` | array of 4 numbers | x, y, width, height in page points, origin at the top left. Finite, with a positive width and height. |
| `link` | string | Optional. The address the picture opens when clicked; see [Links](#links). |
| `angle` | number | Optional, from version 7; absent means upright. The rotation around the center of `rect`, in radians, clockwise on screen. Finite. |

The picture is stretched over `rect`. A reader that finds the attachment missing or unreadable skips the image and keeps the reference, so no data is lost on save.

### Formula

| Key | Type | Description |
|---|---|---|
| `id` | string | A UUID. |
| `source` | string | The math, without the surrounding `$`; what the user edits. |
| `packages` | array of strings | Extra LaTeX packages loaded to typeset it, such as `mathtools`. |
| `rect` | array of 4 numbers | x, y, width, height in page points, origin at the top left. Finite, with a positive width and height. |
| `color` | array of 4 numbers | Red, green, blue and alpha in 0...1. |
| `fontSize` | number | The size of the formula's text in points, positive. |
| `attachment` | string | The file name in `attachments/` of the one-page PDF TeX made from `source`, which is what is drawn. A valid attachment name. |
| `angle` | number | Optional, from version 7; absent means upright. The rotation around the center of `rect`, in radians, clockwise on screen. Finite. |

The cached PDF is stretched over `rect`, so a document opens, prints and exports without TeX. A reader that finds the attachment missing or unreadable skips the formula and keeps it, so no data is lost on save; editing it again renders a new PDF.

### Highlight

| Key | Type | Description |
|---|---|---|
| `id` | string | A UUID, distinct on its page. |
| `rects` | array of arrays | One rectangle per highlighted line, each as `[x, y, width, height]` in the page's coordinates (points, origin at the top left). |
| `color` | array of 4 numbers | Red, green, blue and alpha, 0 to 1. |

Highlights are drawn with a multiply blend so the text below stays readable.

### Background

| Key | Type | Description |
|---|---|---|
| `style` | string | The pattern printed on the paper: `"plain"`, `"ruled"`, `"ruledWithMargin"` (ruled with a vertical margin line on the left), `"grid"`, `"dots"`, `"isometric"` (the isometric graph: lines forming equilateral triangles) or `"isometricDots"` (from version 8: dots on the corners of those triangles). Any other value makes the file corrupted. |
| `paperColor` | array of 4 numbers | The paper color: red, green, blue and alpha, each from 0 to 1. |
| `lineColor` | array of 4 numbers | The color of the pattern's lines and dots, as `paperColor`. |
| `spacing` | number | The distance between two lines or dots, in points. At least 2. |
| `hidden` | boolean | Optional, from version 8; absent means `false`. When `true` the page shows plain white instead of its pattern and its PDF page: the Background pseudo-layer is hidden. Exports draw it the same way. |

Readers clamp a color component outside 0 to 1 and a spacing under 2 to the nearest valid value, as the app does for any value it is given. A file written by Kakimo is unchanged by this.

### Layer

| Key | Type | Description |
|---|---|---|
| `id` | string (UUID) | Identifies the layer on its page. |
| `name` | string | The name shown in the layers panel. |
| `visible` | boolean | Whether the layer is drawn. A hidden layer keeps its strokes. |
| `strokes` | array of [strokes](#stroke) | The strokes in drawing order: later strokes cover earlier ones. |

### Stroke

| Key | Type | Description |
|---|---|---|
| `points` | array of numbers | The points of the stroke in drawing order, flat, six numbers per point (see below). Its length is a multiple of 6; it may be empty. |
| `pen` | [pen](#pen) | The stroke's style. Required from version 5; a stroke of an earlier version has none and opens with the standard pen (thin black ink, solid, no fill). |
| `polyline` | boolean | Whether the points are joined by straight segments (shapes: lines, rectangles, arrows…) instead of a smooth curve (freehand ink). Required from version 5; a stroke of an earlier version has none and opens as freehand. |

Each point is six consecutive numbers, all finite:

| Offset | Value | Range |
|---|---|---|
| 0 | `x`: horizontal position, in points from the page's left edge | any |
| 1 | `y`: vertical position, in points from the page's top edge | any |
| 2 | `pressure`, from no force to full force | 0 to 1 |
| 3 | `tiltX`: tilt along the horizontal axis, -1 leaning left, 1 leaning right, 0 upright | -1 to 1 |
| 4 | `tiltY`: tilt along the vertical axis, -1 leaning up, 1 leaning down, 0 upright | -1 to 1 |
| 5 | `time`: seconds since the stroke's first point, never decreasing | 0 or more |

A flat array keeps files about half the size of one object per point. The points are raw pen input; the stroke's look comes from its `pen`, so restyling a stroke never changes its points.

Readers normalize points as live input is: pressure and tilt are clamped to their ranges, a time earlier than the previous point's takes that point's time, and a point at the same position as the previous one is merged into it, keeping its pressure and tilt. A file written by Kakimo is unchanged by this.

### Pen

| Key | Type | Description |
|---|---|---|
| `kind` | string | What the stroke is: `"pen"` (ink whose width follows pressure), `"highlighter"` (translucent marker that darkens what is under it) or `"whiteout"` (opaque, in the page's paper color, or white on a page showing a PDF, so it hides what is under it whatever `color` says). Any other value makes the file corrupted. |
| `color` | array of 4 numbers | The ink color: red, green, blue and alpha, each from 0 to 1. The alpha is the stroke's opacity. |
| `width` | number | The width at full pressure, in points. 0 or more. |
| `minimumPressureWidth` | number | The share of `width` kept at zero pressure, from 0 to 1. |
| `dash` | string | How the line is broken up: `"solid"`, `"dashed"`, `"dotted"` or `"dashDot"`. Any other value makes the file corrupted. |
| `fill` | number | The opacity, from 0 (no fill) to 1, of the stroke's color filling the area its path encloses once closed by a straight line from its end to its start. |

Readers clamp a color component, `minimumPressureWidth` or `fill` outside 0 to 1 and a negative `width` to the nearest valid value, as the app does for any value it is given. A file written by Kakimo is unchanged by this.

### Example

A one-page US Letter document on ruled paper, with one layer and a two-point stroke, indented here for reading:

```json
{
  "format": "kakimo",
  "pages": [
    {
      "activeLayer": "6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",
      "background": {
        "lineColor": [0, 0, 0, 1],
        "paperColor": [1, 1, 1, 1],
        "spacing": 20,
        "style": "ruled"
      },
      "height": 792,
      "layers": [
        {
          "id": "6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",
          "name": "Ink",
          "strokes": [
            {
              "pen": {
                "color": [0, 0, 0, 1],
                "dash": "solid",
                "fill": 0,
                "kind": "pen",
                "minimumPressureWidth": 0.25,
                "width": 1.41
              },
              "points": [10, 20, 0.5, -0.25, 0.75, 0, 30.5, 40, 1, 0, 0, 0.125],
              "polyline": false
            }
          ],
          "visible": true
        }
      ],
      "width": 612
    }
  ],
  "version": 6
}
```

A page annotating the first page of an attached `lecture.pdf`, with one highlight, looks like this; the package then holds `attachments/lecture.pdf`:

```json
{
  "activeLayer": "6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",
  "background": {
    "lineColor": [0, 0, 0, 1],
    "paperColor": [1, 1, 1, 1],
    "spacing": 20,
    "style": "plain"
  },
  "height": 792,
  "highlights": [
    {
      "color": [1, 0.9, 0.2, 0.4],
      "id": "0C2E8B5A-3F1D-4A7C-9E6B-5D4A3C2B1A09",
      "rects": [[72, 100, 240, 14]]
    }
  ],
  "layers": [
    {
      "id": "6F1C2A4E-0B7D-4E8A-9C3F-2D5B8E1A7C40",
      "name": "Ink",
      "strokes": [],
      "visible": true
    }
  ],
  "pdf": { "attachment": "lecture.pdf", "page": 0 },
  "width": 612
}
```

## Text box

| Key | Type | Meaning |
|---|---|---|
| `id` | UUID string | Identifies the box on its page. |
| `text` | string | The text; line breaks start new lines. |
| `x`, `y` | number | The left and top edges, in page points. |
| `width` | number | The width the text wraps in, in points; its height follows from the text. |
| `font` | string | Font name; an unknown name falls back to Helvetica. |
| `size` | number | Font size in points. |
| `bold` | boolean | Whether the bold face is used. |
| `italic` | boolean | Optional, from version 7; absent means not italic. Whether the italic face is used. |
| `alignment` | `left`, `center`, `right` or `justified` | Line alignment. `justified` is from version 7. |
| `color` | four numbers | Red, green, blue, alpha in 0...1. |
| `link` | string | Optional. The address the box opens when clicked; see [Links](#links). |
| `angle` | number | Optional, from version 7; absent means upright. The rotation around the box's center, in radians, clockwise on screen. Finite. |

### Links

A `link` is an absolute `http`, `https` or `mailto` address with a host (or a mailto recipient). A reader refuses a file whose `link` is anything else, including an address with surrounding spaces or without a scheme. Exports to PDF turn each link into a clickable link over the object's area.

## Versions and compatibility

- A reader reads every version up to its own and refuses a file with a later `version`, reporting it as written by a newer Kakimo, rather than opening it and dropping what it does not know on the next save. It reads `format` and `version` before the rest, so a later version is reported as such even when its body no longer fits this schema.
- Readers ignore keys they do not know.
- Adding an element that older readers could ignore without losing data on save is still a new version, since they would drop it when saving: every change to what a document holds increases `version`, and this file describes each version's additions.
- A reader refuses, as corrupted, a file that breaks a rule above: missing or mistyped keys, no page, a page without layers or with two layers sharing an `id`, a non-positive or non-finite page size, a page of version 2 or later without `background`, a `pdf` with a negative `page` or an invalid `attachment` name, a highlight rectangle without four numbers, a `latex` formula with an invalid `attachment` name, a rectangle that is not four finite numbers with a positive size, a color without four components or a non-positive `fontSize`, an `image` with an invalid `attachment` name or a rectangle that is not four finite numbers with a positive size, a stroke of version 5 or later without `pen` or `polyline`, a background `style`, pen `kind` or `dash` this version does not know, a color without exactly four components, a `points` length that is not a multiple of 6, a non-finite number (including an `angle`), or an `attachments` entry that is not a folder or holds a subfolder.

## History

| Version | Changes |
|---|---|
| 1 | First version: pages with size, layers with name and visibility, active layer, strokes with pressure, tilt and time, attachments. |
| 2 | Page `background`: pattern, paper color, line color and spacing. Version 1 pages open on plain white paper. |
| 3 | Page `pdf`: the page of an attached PDF drawn as the paper. Older pages have none. |
| 4 | Page `highlights`: highlights over the page's text. Older pages have none. |
| 5 | Stroke `pen` (kind, color and opacity, width, pressure share, dash, fill) and `polyline`. Strokes of earlier versions open with the standard pen, as freehand. |
| 6 | Page `texts`: text boxes. Older pages have none. |
| 6 | Page `images`: pictures stored as attachments and placed on the page. |
| 6 | Page `latex`: formulas with their source and a cached PDF attachment. |
| 6 | Optional `link` on text boxes and images. |
| 7 | Optional `angle` on text boxes, images and formulas, optional `italic` and the `justified` alignment on text boxes. A version 6 file opens unchanged. |
| 8 | Background style `isometricDots` and optional `hidden` on the background. A version 7 file opens unchanged. |
