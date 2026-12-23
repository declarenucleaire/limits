#!/bin/bash
# Compiles Limits into an app bundle, unsigned. Used by build.sh and package.sh.
# Usage: scripts/bundle.sh <path to Limits.app>
# Set VERSION for the version number, and ARCHS="arm64 x86_64" to run on both kinds of Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$1"
VERSION="${VERSION:-0.0.0}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$WORK/icon.iconset"
SLICES=()
for arch in ${ARCHS:-$(uname -m)}; do
  xcrun --sdk macosx swiftc -O -swift-version 5 -parse-as-library -module-name Limits \
    -target "$arch-apple-macos14.0" Sources/Core.swift Sources/ClaudeCode.swift Sources/App.swift -o "$WORK/Limits-$arch"
  SLICES+=("$WORK/Limits-$arch")
done
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/Limits"

for s in 16 32 128 256 512; do
  sips -z $s $s Resources/icon.png --out "$WORK/icon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) Resources/icon.png --out "$WORK/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

sed "s/@VERSION@/$VERSION/" Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
