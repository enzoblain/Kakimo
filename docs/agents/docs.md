# Documentation

Read when your task changes behavior, setup, architecture, environment variables, folders or a public API, or edits the README. Docs are updated **in the same pull request as the change**; a PR that changes behavior without its docs is incomplete and the reviewer flags it.

| If your change... | Update |
|---|---|
| adds or changes a user-facing feature | README: *Features*, screenshots if the UI changed |
| changes the architecture, a component or a data flow | README: *How it works*, and `docs/architecture.md` |
| changes setup, commands, dependencies or prerequisites | README: *Development*, and the commands in `CLAUDE.md` |
| adds or renames an environment variable | `.env.example` |
| adds, moves or removes a top-level folder | README: *Project structure* |
| changes a public type or function of `KakimoKit` | its doc comment |
| changes the file format | `docs/file-format.md`, and the format version |
| finishes or drops a planned item | README: *Status* |

- English, professional tone, no secrets, nothing the code does not actually do; never describe a feature before it works.
- Docs go in the same commit or in a `docs(<scope>): ...` commit on the same branch; architecture notes that do not fit the README go in `docs/`, diagrams in Mermaid.

## README structure

1. Title, one-line pitch, badges (CI, license, latest release).
2. **Screenshot**: one or two screenshots or a GIF of the app, once there is something to show.
3. **Why**: the problem with handwriting on a Mac today, in two or three sentences.
4. **Features**: what works now, grouped as in the project scope (writing, shapes and geometry, selection, text and media, pages, layers, PDF, display, files, input, customization). Never list a feature before it works.
5. **Install**: download link of the signed and notarized release, system requirements (macOS 26 or later).
6. **How it works**: architecture (app, `KakimoKit`, file format), with a Mermaid diagram; detail in `docs/architecture.md`.
7. **Development**: prerequisites (Xcode version), build, test and format commands, link to `CLAUDE.md` and the roadmap.
8. **Status**: current milestone and what comes next.
9. **Acknowledgements**: inspired by Xournal++, with a link; no code is taken from it.
10. **License**.

Concise and factual: no marketing superlatives, no emoji in headings, no claim the code does not support.
