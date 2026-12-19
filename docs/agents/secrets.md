# Secrets

Read when your task touches config, environment variables, code signing, notarization, release automation or credentials. The `pre-commit` hook blocks environment files, key material and common secret patterns, but it cannot catch everything.

Secrets (signing certificates and their passwords, App Store Connect API keys, notarization credentials, tokens, passwords) never go in code, tests, fixtures, docs, comments, commit messages, logs or screenshots.

- **Project secrets** (CI tokens, development keys) live **only in environment variables**; every variable is listed in `.env.example` with an empty or dummy value and a comment.
- **User secrets** (a key or password the user enters in the app) live **only in the platform's secure store**: the Keychain. Never in preferences, plain files, local databases or logs, and never sent anywhere but the service they are for. The user can replace or remove them, and the app says so when the store refuses one. A development build may read one from an environment variable first; the shipped app must not depend on it.
- **Release secrets** (Developer ID certificate, notarization credentials) live in GitHub Actions secrets for CI and in the login keychain locally, never in a committed file or a build log. Signing identities are referenced by name, never embedded.
- **The app sends nothing anywhere** unless a feature needs it and the user knows: no analytics, no telemetry, no network call by default.
- Never log secrets or full request headers; redact them in errors.
- **A committed or exposed secret:** stop and tell the user. The key must be revoked and rotated; removing it from history is not enough once pushed.
- A known false positive (a public, documented test key) can be allowed with a trailing `secret-scan:allow` comment, only with the user's approval.
