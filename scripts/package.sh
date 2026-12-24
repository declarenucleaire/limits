#!/bin/bash
# Makes dist/Limits.dmg, the download people install from.
# With SIGN_IDENTITY set it signs the app. With NOTARY_KEY_FILE, NOTARY_KEY_ID and NOTARY_ISSUER_ID set as well,
# Apple checks it, so it opens without warnings. With UPDATE_KEY, the private update key, the app can update itself and
# this also makes dist/appcast.xml, which tells installed copies about this version.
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
  for try in 1 2 3; do # the connection to Apple can drop. If Apple turns the app down, stapling stops this instead
    xcrun notarytool submit "$upload" --key "$NOTARY_KEY_FILE" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" --wait --timeout 30m && break
    [ $try = 3 ] && exit 1
    sleep 20
  done
  xcrun stapler staple "$1"
}

mkdir -p dist "$WORK/disk"
if [ -n "${UPDATE_KEY:-}" ]; then
  UPDATE_PUBLIC_KEY="$(xcrun swift scripts/public-key.swift)"
  export UPDATE_PUBLIC_KEY
fi
ARCHS="${ARCHS:-arm64 x86_64}" bash scripts/bundle.sh "$APP"
bash scripts/sign.sh "$APP" "$SIGN"
notarize "$APP"

# The window people see: a picture with an arrow, and the two icons in place.
xcrun --sdk macosx swiftc -swift-version 5 scripts/background.swift -o "$WORK/background"
"$WORK/background" "$WORK"
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$WORK/background.tiff" 2>/dev/null
python3 -m venv "$WORK/python"
"$WORK/python/bin/pip" install --quiet --disable-pip-version-check dmgbuild==1.6.7
for try in 1 2 3; do # now and then macOS is still busy with the disk image when it should close
  rm -f "$DMG"
  "$WORK/python/bin/dmgbuild" -s scripts/disk.py -D app="$APP" -D background="$WORK/background.tiff" Limits "$DMG" && break
  [ $try = 3 ] && exit 1
  hdiutil detach /Volumes/Limits -force -quiet || true
  sleep 10
done
if [ -n "$SIGN" ]; then codesign --force --timestamp --sign "$SIGN" "$DMG"; fi
notarize "$DMG"
if [ -n "$SIGN" ] && [ -n "${NOTARY_KEY_FILE:-}" ]; then
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG" # the same check a Mac makes
fi
(cd dist && shasum -a 256 Limits.dmg > Limits.dmg.sha256)
if [ -n "${UPDATE_KEY:-}" ]; then
  source scripts/sparkle.sh
  SIGNATURE="$(printf '%s' "$UPDATE_KEY" | tr -d '[:space:]' | "$SPARKLE/bin/sign_update" --ed-key-file - "$DMG")" # the signature and the length
  URL="${DOWNLOAD:-https://github.com/declarenucleaire/limits/releases/download/v$VERSION/Limits.dmg}"
  cat > dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Limits</title>
    <item>
      <title>Limits $VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="$URL" type="application/octet-stream" $SIGNATURE />
    </item>
  </channel>
</rss>
XML
  xmllint --noout dist/appcast.xml
fi
echo "Made $DMG"
