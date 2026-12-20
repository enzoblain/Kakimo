#!/bin/bash
# Builds Kakimo for distribution outside the App Store: archives the app,
# signs it with a Developer ID certificate, notarizes and staples the app,
# packs it in a DMG, then signs, notarizes and staples the DMG.
#
# Used by .github/workflows/release.yml and runnable locally; docs/release.md
# explains the setup. Every input comes from the environment (see
# .env.example); nothing secret is passed on a command line or printed.
#
# Required:
#   RELEASE_VERSION     marketing version, e.g. 1.2.0
#   DEVELOPMENT_TEAM    Apple Developer team ID of the certificate
#   and either NOTARY_KEYCHAIN_PROFILE (a profile saved with
#   `xcrun notarytool store-credentials`), or NOTARY_API_KEY_PATH,
#   NOTARY_API_KEY_ID and NOTARY_API_ISSUER_ID (an App Store Connect API key).
# Optional:
#   RELEASE_BUILD       build number; defaults to the commit count of HEAD
#   RELEASE_OUTPUT      output folder; defaults to build/release
#
# Prints the path of the finished DMG on its last line.

set -euo pipefail

fail() {
  echo "release: $*" >&2
  exit 1
}

: "${RELEASE_VERSION:?release: set RELEASE_VERSION, e.g. 1.2.0}"
: "${DEVELOPMENT_TEAM:?release: set DEVELOPMENT_TEAM to the Apple Developer team ID}"
[[ "$RELEASE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || fail "RELEASE_VERSION must look like 1.2.0, got '$RELEASE_VERSION'"

repo_root=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo_root"

build_number=${RELEASE_BUILD:-$(git rev-list --count HEAD)}
output=${RELEASE_OUTPUT:-build/release}
identity="Developer ID Application"

notary_auth=()
if [[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
  notary_auth=(--keychain-profile "$NOTARY_KEYCHAIN_PROFILE")
elif [[ -n "${NOTARY_API_KEY_PATH:-}" && -n "${NOTARY_API_KEY_ID:-}" && -n "${NOTARY_API_ISSUER_ID:-}" ]]; then
  [[ -f "$NOTARY_API_KEY_PATH" ]] || fail "NOTARY_API_KEY_PATH does not point to a file"
  notary_auth=(--key "$NOTARY_API_KEY_PATH" --key-id "$NOTARY_API_KEY_ID" --issuer "$NOTARY_API_ISSUER_ID")
else
  fail "set NOTARY_KEYCHAIN_PROFILE, or NOTARY_API_KEY_PATH, NOTARY_API_KEY_ID and NOTARY_API_ISSUER_ID"
fi

# A stale archive or export would be signed or shipped by mistake.
rm -rf "$output"
mkdir -p "$output"
archive="$output/Kakimo.xcarchive"
export_dir="$output/export"
app="$export_dir/Kakimo.app"
dmg="$output/Kakimo-$RELEASE_VERSION.dmg"

# Submits a file to the notary service and waits for its verdict. notarytool
# exits 0 even when Apple rejects the file, so the status is read from its
# report, and the rejection log is printed to show why.
notarize() {
  local file=$1 report="$output/notary-$(basename "$1").json" status id
  echo "release: notarizing $(basename "$file")"
  xcrun notarytool submit "$file" "${notary_auth[@]}" --wait --output-format json >"$report"
  status=$(plutil -extract status raw -o - "$report")
  if [[ "$status" != "Accepted" ]]; then
    id=$(plutil -extract id raw -o - "$report")
    xcrun notarytool log "$id" "${notary_auth[@]}" >&2 || true
    fail "notarization of $(basename "$file") ended with status '$status'"
  fi
}

echo "release: archiving Kakimo $RELEASE_VERSION ($build_number)"
# Manual signing with the Developer ID identity overrides the project's ad hoc
# "Sign to Run Locally" setting, which only suits development builds.
xcodebuild archive \
  -project Kakimo.xcodeproj \
  -scheme Kakimo \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$archive" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$identity" \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  MARKETING_VERSION="$RELEASE_VERSION" \
  CURRENT_PROJECT_VERSION="$build_number"

# The developer-id export re-signs the app and its embedded `kakimo` tool with
# a secure timestamp and the hardened runtime, as notarization requires.
export_options="$output/ExportOptions.plist"
plutil -create xml1 "$export_options"
plutil -insert method -string developer-id "$export_options"
plutil -insert signingStyle -string manual "$export_options"
plutil -insert signingCertificate -string "$identity" "$export_options"
plutil -insert teamID -string "$DEVELOPMENT_TEAM" "$export_options"
xcodebuild -exportArchive \
  -archivePath "$archive" \
  -exportPath "$export_dir" \
  -exportOptionsPlist "$export_options"

echo "release: checking the signatures"
codesign --verify --deep --strict --verbose=2 "$app"
for code in "$app" "$app/Contents/Helpers/kakimo"; do
  details=$(codesign --display --verbose=4 "$code" 2>&1)
  grep -q "^Authority=$identity: .*($DEVELOPMENT_TEAM)$" <<<"$details" \
    || fail "$code is not signed by a $identity certificate of team $DEVELOPMENT_TEAM"
  grep -q '^Timestamp=' <<<"$details" || fail "$code has no secure timestamp"
  grep -Eq '^CodeDirectory .*flags=.*runtime' <<<"$details" \
    || fail "$code does not enable the hardened runtime"
done

# The app is notarized and stapled on its own first, so that a copy dragged
# out of the DMG passes Gatekeeper offline too.
app_zip="$output/Kakimo.zip"
ditto -c -k --keepParent "$app" "$app_zip"
notarize "$app_zip"
xcrun stapler staple "$app"
rm "$app_zip"

echo "release: building the disk image"
staging="$output/dmg"
mkdir "$staging"
ditto "$app" "$staging/Kakimo.app"
ln -s /Applications "$staging/Applications"
hdiutil create -volname Kakimo -srcfolder "$staging" -fs HFS+ -format UDZO -ov "$dmg"
rm -rf "$staging"
codesign --sign "$identity" --timestamp "$dmg"
notarize "$dmg"
xcrun stapler staple "$dmg"

echo "release: checking Gatekeeper accepts the disk image and the app inside"
xcrun stapler validate "$dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
mount_point=$(mktemp -d)
hdiutil attach "$dmg" -readonly -nobrowse -mountpoint "$mount_point" >/dev/null
trap 'hdiutil detach "$mount_point" -quiet || true' EXIT
spctl --assess --type execute --verbose=2 "$mount_point/Kakimo.app"
xcrun stapler validate "$mount_point/Kakimo.app"

echo "$dmg"
