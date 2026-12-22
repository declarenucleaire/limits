#!/bin/bash
# Makes dist/Limits.dmg, the download people install from.
# With SIGN_IDENTITY set it signs the app. With NOTARY_KEY_FILE, NOTARY_KEY_ID and NOTARY_ISSUER_ID set as well,
# Apple checks it, so it opens without warnings.
set -euo pipefail
cd "$(dirname "$0")/.."
SIGN="${SIGN_IDENTITY:-}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/disk/Limits.app" DMG="dist/Limits.dmg"

notarize() { # Apple's check, then attach its approval so it also works offline
  [ -n "$SIGN" ] && [ -n "${NOTARY_KEY_FILE:-}" ] || return 0
  local upload="$1"
  if [ -d "$1" ]; then upload="$WORK/upload.zip"; ditto -c -k --keepParent "$1" "$upload"; fi
  xcrun notarytool submit "$upload" --key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" --wait --timeout 30m
  xcrun stapler staple "$1"
}

mkdir -p dist "$WORK/disk"
ARCHS="${ARCHS:-arm64 x86_64}" bash scripts/bundle.sh "$APP"
if [ -n "$SIGN" ]; then codesign --force --options runtime --timestamp --sign "$SIGN" "$APP"; else codesign --force --sign - "$APP"; fi
codesign --verify --strict --verbose=2 "$APP"
notarize "$APP"

ln -s /Applications "$WORK/disk/Applications"
rm -f "$DMG"
hdiutil create -volname Limits -srcfolder "$WORK/disk" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
if [ -n "$SIGN" ]; then codesign --force --timestamp --sign "$SIGN" "$DMG"; fi
notarize "$DMG"
if [ -n "$SIGN" ] && [ -n "${NOTARY_KEY_FILE:-}" ]; then
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG" # the same check a Mac makes
fi
(cd dist && shasum -a 256 Limits.dmg > Limits.dmg.sha256)
echo "Made $DMG"
