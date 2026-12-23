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

# The window people see: a picture with an arrow, and the two icons in place.
xcrun --sdk macosx swiftc -swift-version 5 scripts/background.swift -o "$WORK/background"
"$WORK/background" "$WORK"
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$WORK/background.tiff" 2>/dev/null
python3 -m venv "$WORK/python"
"$WORK/python/bin/pip" install --quiet --disable-pip-version-check dmgbuild==1.6.7
rm -f "$DMG"
"$WORK/python/bin/dmgbuild" -s scripts/disk.py -D app="$APP" -D background="$WORK/background.tiff" Limits "$DMG"
if [ -n "$SIGN" ]; then codesign --force --timestamp --sign "$SIGN" "$DMG"; fi
notarize "$DMG"
if [ -n "$SIGN" ] && [ -n "${NOTARY_KEY_FILE:-}" ]; then
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG" # the same check a Mac makes
fi
(cd dist && shasum -a 256 Limits.dmg > Limits.dmg.sha256)
echo "Made $DMG"
