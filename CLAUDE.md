# Kakimo

A native Mac app to handwrite and annotate PDFs with a stylus, with the full toolset of Xournal++ and a modern macOS interface.

Personal project, built to be published as a signed and notarized Mac app. No deadline.

## Project context

- **Project note** (Obsidian vault, in French): `~/Obsidian/Projets/Kakimo/Projet.md`. Scope, architecture, plan, risks, decision log. When your work decides something about scope, stack, architecture or way of working, add a French line to its decision log (`- YYYY-MM-DD — décision — raison`, with the PR number) and update the part of the plan it changes. It is outside the repository: nothing to commit.
- **Roadmap**: [`docs/roadmap.md`](docs/roadmap.md), the task breakdown. Work only on your task; update its row in your own pull request.
- **Study Xournal++ first.** Before implementing a feature, look at how Xournal++ does it (source of `xournalpp/xournalpp`, cloned outside this repository), and keep only what the project note puts in scope. Reproduce the behavior, **never copy its code**: Xournal++ is GPL.
- **Detailed rules**, read only when your task needs them:

| Read | When your task... |
|---|---|
| [`docs/agents/secrets.md`](docs/agents/secrets.md) | touches config, environment variables, signing, notarization or credentials |
| [`docs/agents/docs.md`](docs/agents/docs.md) | changes behavior, setup, architecture, the file format, folders or a public API (it says which doc to update), or edits the README |
| [`docs/agents/hygiene.md`](docs/agents/hygiene.md) | adds files, dependencies or folders, or before opening a pull request |
| [`docs/agents/review.md`](docs/agents/review.md) | is a review, or needs one |
| [`docs/agents/ui.md`](docs/agents/ui.md) | builds or changes anything a user sees (windows, toolbars, menus, panels, copy) |

## One task per session

- A session handles **exactly one task**: a roadmap row, a review or an audit. A session started by the pilot (`/pilot`) has its task confirmed; otherwise propose the next ⬜ task whose dependencies are ✅ and wait for confirmation.
- Read this file, the project note, the roadmap, and only what the task needs.
- Work outside the task (another feature, a bug elsewhere) goes to a new session: say so and hand it off. Review fixes for this task are part of it.
- **End** once the pull request is open and its checks have run; do not start the next task. Report: PR number, CI result, what was done, how it was tested, anything uncertain. Without the pilot, suggest `/pilot` for the next task.
- Nothing lives only in the conversation: what the next session needs goes in the PR body, the roadmap row or the decision log.
- Parallel sessions on one machine each use their own git worktree.

## Stack and commands

- Stack: Swift 6, SwiftUI with AppKit where needed (drawing view, tablet events), PDFKit, Core Graphics. macOS 26 minimum. `Kakimo.xcodeproj` holds the app; `KakimoKit/` is a Swift package with the document model and drawing engine, free of UI code.
- Format: `swift format lint --recursive --strict .`
- Test the core: `swift test --package-path KakimoKit`
- Build the app: `xcodebuild -project Kakimo.xcodeproj -scheme Kakimo -destination 'platform=macOS' build`
- Test the app (hosted tests in `KakimoTests/`): `xcodebuild -project Kakimo.xcodeproj -scheme Kakimo -destination 'platform=macOS' test`
- Release: push a `vX.Y.Z` tag (CI runs `scripts/release.sh`); see [`docs/release.md`](docs/release.md).
- Run: open the project in Xcode and run the `Kakimo` scheme, or launch the built app.

## Rules

### Language

Everything in the repository is in **English**: code, identifiers, comments, commits, docs, README, issues, pull requests. Talking to the user (chat, questions, reports) is always in **French**.

### Commits

[Conventional Commits](https://www.conventionalcommits.org/), enforced by `.githooks/commit-msg`: `<type>(<scope>): <subject>`, types `feat fix docs style refactor perf test build ci chore revert`, imperative lowercase subject, no trailing period, 72 characters max. One logical change per commit; every commit builds. Never `--no-verify`: if a hook blocks by mistake, tell the user.

### Branches and pull requests

**Never commit or push to `main`** (the hooks block it). Work is organised by feature; the full rules are in [`docs/agents/branches.md`](docs/agents/branches.md), read them before your first branch:
- Each feature (a roadmap milestone) has a branch `feature/<name>` from `main`; nobody commits on it directly.
- Each task gets a branch `<type>/<name>-<task>` from its feature branch, and a pull request back into it, squash-merged once CI passes and any required review has no blocking finding.
- A feature reaches `main` only when finished, in one squash pull request reviewed in full by a separate agent.
- Merging is autonomous when these conditions are met: never ask for a go-ahead, never merge when they are not.

**CI.** Every pull request must pass the `ci` check before merging. Never disable a job, skip a test or loosen a lint rule to make it pass; fix the cause or tell the user.

### Process level

This project runs at the **`light`** level: one branch and one pull request per task, each task a feature or part of one (a feature too big for one session is split into tasks sharing its task branch; the last one opens the PR). A separate review is required only for PRs touching secrets, signing, notarization or the file format, or changing more than about 300 lines, and always for a feature branch merged into `main`. Review comments do not block the merge; blocking findings must be fixed.

### Always

- No secret in code, tests, docs, comments, commits or logs: environment variables only, listed in `.env.example`. If one is committed or exposed, stop and tell the user at once.
- Comments explain why, not what; no commented-out code, no vague `TODO`; public functions have a doc comment.
- Docs are updated in the same pull request as the change (`docs/agents/docs.md` says which).
- No scratch files, dead code or template leftovers.
