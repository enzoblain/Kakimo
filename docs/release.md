# Releasing Kakimo

Kakimo ships outside the Mac App Store as a DMG holding the app, signed with a Developer ID certificate and notarized by Apple, so Gatekeeper opens it without warnings. Pushing a version tag builds that DMG in CI and publishes it as a GitHub release.

## How a release is built

[`scripts/release.sh`](../scripts/release.sh) does the whole build, in CI and locally:

1. Archives the `Kakimo` scheme in the Release configuration, with the version and build number given to it, signed manually with the `Developer ID Application` identity instead of the project's ad hoc development signing.
2. Exports the archive with the `developer-id` method, which signs the app and its embedded `kakimo` tool (`Contents/Helpers/kakimo`) with a secure timestamp and the hardened runtime, then checks both signatures.
3. Notarizes the app with `notarytool` and staples the ticket to it, so a copy dragged out of the DMG also opens offline.
4. Builds `Kakimo-<version>.dmg` (the app and a link to `/Applications`), signs it, notarizes it and staples it.
5. Mounts the DMG and checks that Gatekeeper accepts it and the app inside: `stapler validate` and `spctl --assess` on both. The script stops at the first step that fails; when Apple rejects a submission it prints the notary log.

[`.github/workflows/release.yml`](../.github/workflows/release.yml) runs it when a tag `vX.Y.Z` is pushed: it imports the certificate into a throwaway keychain, writes the API key to a private temporary file, runs the script with `RELEASE_VERSION=X.Y.Z`, creates the GitHub release for the tag with the DMG attached and generated notes, and deletes the keychain and the key whatever the outcome. The build number is the commit count of the tagged commit, so it grows with every release.

## One-time setup

You need a paid Apple Developer Program membership.

1. **Developer ID certificate.** In Xcode, Settings > Accounts > Manage Certificates, add a *Developer ID Application* certificate (only the account holder can create one). It lands in the login keychain with its private key.
2. **App Store Connect API key** for notarization. In App Store Connect, Users and Access > Integrations > App Store Connect API, create a team key with the *Developer* role. Note its key ID and the issuer ID shown above the list, and download the `.p8` file (it can be downloaded only once).
3. **GitHub Actions secrets.** In the repository's Settings > Secrets and variables > Actions, add:

   | Secret | Value |
   |---|---|
   | `DEVELOPER_ID_CERTIFICATE_P12_BASE64` | the certificate and its private key, exported from Keychain Access as `.p12` (select both, File > Export Items), base64-encoded: `base64 -i DeveloperID.p12 \| pbcopy` |
   | `DEVELOPER_ID_CERTIFICATE_PASSWORD` | the password chosen for that `.p12` export |
   | `DEVELOPMENT_TEAM` | the team ID, ten characters, shown in the certificate name and on the developer account's Membership page |
   | `NOTARY_API_KEY_P8_BASE64` | the `.p8` file, base64-encoded: `base64 -i AuthKey_XXXXXXXXXX.p8 \| pbcopy` |
   | `NOTARY_API_KEY_ID` | the API key's ID |
   | `NOTARY_API_ISSUER_ID` | the issuer ID |

   Delete the exported `.p12` and `.p8` from disk afterwards (keep the `.p8` in a password manager if you want it again). [`.env.example`](../.env.example) lists every variable.

The workflow fails at its first step, naming the missing secret, if one is not set.

## Cutting a release

From an up-to-date `main` whose CI is green:

```bash
git switch main && git pull
git tag -a v1.0.0 -m "Kakimo 1.0.0"
git push origin v1.0.0
```

Follow the *release* workflow in the Actions tab; the release appears under Releases with `Kakimo-1.0.0.dmg` once notarization is done, usually within minutes. Only tags of the form `vX.Y.Z` start it. The version in the tag overrides `MARKETING_VERSION` of the project for that build; nothing is committed.

If the workflow fails before the release is created, fix the cause on a branch and merge it, then move the tag to the fixed commit:

```bash
git push origin :refs/tags/v1.0.0 && git tag -d v1.0.0
git switch main && git pull
git tag -a v1.0.0 -m "Kakimo 1.0.0" && git push origin v1.0.0
```

## Releasing from a Mac

The same script runs locally, with the certificate in the login keychain and the notarization credentials stored in it once:

```bash
xcrun notarytool store-credentials kakimo-notary \
  --key AuthKey_XXXXXXXXXX.p8 --key-id <key ID> --issuer <issuer ID>
RELEASE_VERSION=1.0.0 DEVELOPMENT_TEAM=<team ID> NOTARY_KEYCHAIN_PROFILE=kakimo-notary \
  scripts/release.sh
```

The DMG is written to `build/release/`, which git ignores. Publishing it is then up to you: `gh release create v1.0.0 build/release/Kakimo-1.0.0.dmg`.

## Checking a release by hand

On another Mac, or after downloading the DMG from the release page:

```bash
spctl -a -t open --context context:primary-signature -v Kakimo-1.0.0.dmg
spctl -a -v /Applications/Kakimo.app    # after copying the app from the DMG
xcrun stapler validate /Applications/Kakimo.app
```

`spctl` must answer `accepted` with `source=Notarized Developer ID`.
