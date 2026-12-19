# User interface

Read when your task builds or changes anything a user sees: windows, toolbars, menus, palettes, panels, sheets, settings, copy. The goal is a **real Mac app**: it looks and behaves like the apps that ship with macOS, following Apple's Human Interface Guidelines, not like a web page or a port.

## Skills to use

If these Claude Code skills are installed, load them before writing UI code, in this order, and follow them:

| Skill | When |
|---|---|
| `apple-design` | every UI task, first: macOS conventions, HIG, native controls |
| VectorLab `defaults`, `anti-slop` | every UI task (see the glass exception below) |
| VectorLab `keyboard`, `icon-buttons`, `motion`, `reduced-motion` | interaction, toolbars, animation |
| UI/UX Behaves `ui-ux` plus the one for the component (`ui-ux-dialog`, `ui-ux-form`, `ui-ux-tabs`...) | every state the task adds |

The VectorLab rules written for the web (HTML, viewport widths, CSS) do not apply; the macOS conventions below replace them.

## Rules

- **Native first.** SwiftUI and AppKit system controls, SF Symbols, system fonts and semantic colors. No custom control when a system one exists.
- **Liquid Glass, the system way.** Toolbars, palettes, panels and the floating toolbox use the system glass (`.glassEffect`, SwiftUI materials). Never imitate glass by hand (custom blur, hand-tuned transparency). The `anti-slop` rule against glassmorphism does not apply to these system materials, only to imitations.
- **Complete menu bar.** Every command is in the menu bar with its standard shortcut (⌘N, ⌘O, ⌘S, ⌘Z, ⇧⌘Z, ⌘C, ⌘V, ⌘+, ⌘-, ⌘P...); custom shortcuts do not clash with system ones.
- **Windows.** Document windows are resizable, restore their state, support full screen, tabs and the standard title bar (document name, edited dot, versions menu).
- **Appearance.** Light and dark mode, accent color, increased contrast and reduced transparency are all respected.
- **Every state.** Loading, empty (new document), error (file unreadable, LaTeX missing), and success states are handled; errors say what happened and what to do, in a sheet or alert attached to the window.
- **Copy.** Mac terminology (Settings, not Preferences or Options; Move to Trash), title case for menu items and buttons, verbs that say what happens.
- **Accessible.** VoiceOver labels on every control and tool, full keyboard access, focus visible, `accessibilityReduceMotion` respected.
- **Fast ink.** Nothing in the UI may add latency to a stroke being drawn: no layout work or animation on the drawing path.

## Before opening the pull request

Build and launch the app, go through each state the change touches, in light and dark mode, and with the keyboard only. Say in the PR body what you checked, with a screenshot when the change is visible.
