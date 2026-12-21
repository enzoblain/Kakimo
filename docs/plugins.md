# Plugins

Kakimo runs plugins written in JavaScript. A plugin adds commands to the **Plugins** menu; each command can read the document and edit the page the user is on. The model follows Xournal++'s Lua plugins (a folder with a manifest and a script that registers menu entries), with JavaScriptCore instead of Lua.

API version: **1** (`kakimo.apiVersion`).

## Installing a plugin

A plugin is a folder. Kakimo loads plugins from two places, at launch and when you choose **Plugins > Reload Plugins**:

1. The plugins shipped with the app (the sample plugin, *Date Stamp*).
2. The `Kakimo/Plugins` folder in Kakimo's Application Support folder. Kakimo is sandboxed, so this is inside its container: `~/Library/Containers/io.github.enzoblain.Kakimo/Data/Library/Application Support/Kakimo/Plugins/`. **Plugins > Show Plugins Folder** creates it and shows it in the Finder: use it rather than typing the path.

Copy the plugin's folder there, then choose **Reload Plugins**. A plugin that cannot be loaded is skipped; the others still load. While any plugin failed, the Plugins menu shows an item such as *1 Plugin Could Not Be Loaded…*, which opens an alert naming each one with the reason; Reload Plugins also shows that alert when a plugin fails. If two plugins share an identifier, the first one found wins (shipped plugins come first, then folders in alphabetical order).

## Folder layout

```
DateStamp/
├── plugin.json
└── main.js
```

### `plugin.json`

```json
{
  "id": "app.kakimo.date-stamp",
  "name": "Date Stamp",
  "version": "1.0",
  "description": "Writes today's date at the top of the current page and frames the page.",
  "main": "main.js"
}
```

| Key | Required | Meaning |
|---|---|---|
| `id` | yes | Stable identifier, unique among installed plugins; reverse-DNS style is recommended. |
| `name` | yes | The name shown to the user. |
| `version` | no | The plugin's own version, shown to the user. |
| `description` | no | What the plugin does, in one sentence. |
| `main` | no | The script, relative to the folder; `main.js` by default. It must stay inside the folder. |

### The script

The script runs once when the plugin loads. Its job is to register commands with `kakimo.registerCommand`. It cannot touch a document while loading: the document is reachable only while one of its commands runs.

## Running a command

When the user chooses a command, Kakimo calls its `run` function with the focused window's document and current page as the target. Everything the command changes is **one undo step**, named after the command. If `run` throws, or calls the API wrongly, Kakimo shows an alert with the error; changes made before the error stay, and one ⌘Z removes them.

## API

Every function lives on the global `kakimo` object. Coordinates are in points (1/72 inch) from the page's top-left corner, `y` growing downwards. Page indexes start at 0. A call with an invalid argument throws a JavaScript `Error` that says what is wrong.

### `kakimo.registerCommand({ id, title, run })`

Adds a command to the Plugins menu.

- `id` (string): unique within the plugin, without periods. The command's full identifier is `<plugin id>.<id>`.
- `title` (string): the menu item's title, in title case (*Insert Date*).

Titles and plugin names are shown exactly as the plugin author wrote them: Kakimo does not translate them, and the manifest has no localized variants. Only the plugins shipped with Kakimo, whose identifiers start with `app.kakimo.`, have their command titles translated by the app. Write them in the language your users read. The app's own Plugins menu items and its plugin error messages are translated; the messages of errors a script throws through the `kakimo` API are for the plugin author and stay in English.
- `run` (function): called with no argument when the user chooses the command.

### `kakimo.currentPage()` → number

The index of the page the user is on.

### `kakimo.pageCount()` → number

The number of pages in the document.

### `kakimo.pageSize(page)` → `{ width, height }`

The size of a page, in points.

### `kakimo.addPage()` → number

Appends an empty page with the size of the last one, and returns its index.

### `kakimo.addStroke(page, options)`

Draws a stroke on the page's active layer.

| Option | Default | Meaning |
|---|---|---|
| `points` | required | Non-empty array of `{ x, y, pressure }`; `pressure` goes from 0 to 1 and defaults to 1. |
| `color` | black | `[red, green, blue, alpha]`, each from 0 to 1. |
| `width` | 1.41 | Width at full pressure, in points. |
| `polyline` | `true` | `true` joins the points with straight segments, as the shape tools do; `false` smooths them like handwriting. |

### `kakimo.addText(page, options)`

Places a text box.

| Option | Default | Meaning |
|---|---|---|
| `text` | required | The text; `\n` starts a new line. |
| `x`, `y` | required | The box's top-left corner. |
| `width` | 200 | The width the text wraps at, in points. |
| `size` | 14 | Font size, in points. |
| `bold` | `false` | Whether the text is bold. |
| `color` | black | `[red, green, blue, alpha]`, each from 0 to 1. |

### `kakimo.log(message)`

Records a line, prefixed with the plugin's identifier, in the host's log (`PluginHost.log`). It is meant for tests and debugging; the app does not show it.

## Example

The sample plugin, in `KakimoKit/Sources/KakimoKit/Resources/Plugins/DateStamp/`, registers *Insert Date* and *Frame Page*:

```js
kakimo.registerCommand({
  id: "insert-date",
  title: "Insert Date",
  run() {
    const page = kakimo.currentPage();
    const size = kakimo.pageSize(page);
    const today = new Date().toISOString().slice(0, 10);
    kakimo.addText(page, { text: today, x: size.width - 156, y: 18, width: 120, size: 12 });
  },
});
```

## Sandbox and limits

- Each plugin has its own JavaScript context; plugins cannot see each other.
- The `kakimo` object is the only way out: there is no file, network, process or timer access, and no `require` or `import`.
- A command runs on the main thread and Kakimo waits for it: a script that never returns freezes the app. Keep commands short.
- Plugins are trusted code the user chose to install; Kakimo does not sign or verify them.

## Implementation

`PluginHost` in `KakimoKit` (`KakimoKit/Sources/KakimoKit/Plugins/`) finds plugin folders, decodes `PluginManifest`s, evaluates scripts in a `JSContext`, and runs commands against a `Document`. The app's `PluginCommands` builds the Plugins menu from `PluginHost.commands` and passes the focused window's document and current page.
