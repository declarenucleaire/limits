#!/bin/bash
# Compiles Limits into an app bundle, unsigned. Used by build.sh and package.sh.
# Usage: scripts/bundle.sh <path to Limits.app>
# Set VERSION for the version number, and ARCHS="arm64 x86_64" to run on both kinds of Mac.
# UPDATE_PUBLIC_KEY lets the app update itself; without it, it doesn't try.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$1" WIDGET="$1/Contents/PlugIns/LimitsWidget.appex"
VERSION="${VERSION:-0.0.0}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

source scripts/sparkle.sh

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks" "$WIDGET/Contents/MacOS" "$WORK/icon.iconset"
SLICES=() WIDGET_SLICES=()
for arch in ${ARCHS:-$(uname -m)}; do
  xcrun --sdk macosx swiftc -O -swift-version 5 -parse-as-library -module-name Limits \
    -target "$arch-apple-macos14.0" Sources/Core.swift Sources/ClaudeCode.swift Sources/Look.swift Sources/Updater.swift Sources/App.swift \
    -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks ${SWIFT_FLAGS:-} -o "$WORK/Limits-$arch"
  SLICES+=("$WORK/Limits-$arch")
  # The desktop widget is a program of its own inside the app, which macOS starts through _NSExtensionMain.
  xcrun --sdk macosx swiftc -O -swift-version 5 -parse-as-library -module-name LimitsWidget -application-extension \
    -target "$arch-apple-macos14.0" Sources/Core.swift Sources/Look.swift Widget/Widget.swift \
    -Xlinker -e -Xlinker _NSExtensionMain -o "$WORK/LimitsWidget-$arch"
  WIDGET_SLICES+=("$WORK/LimitsWidget-$arch")
done
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/Limits"
lipo -create "${WIDGET_SLICES[@]}" -output "$WIDGET/Contents/MacOS/LimitsWidget"
sed "s|@VERSION@|$VERSION|" Widget/Info.plist > "$WIDGET/Contents/Info.plist"

for s in 16 32 128 256 512; do
  sips -z $s $s Resources/icon.png --out "$WORK/icon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) Resources/icon.png --out "$WORK/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

# Sparkle, without the parts only sandboxed apps or developers need. sign.sh signs what is left.
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
for part in XPCServices Headers PrivateHeaders Modules; do
  rm -rf "$APP/Contents/Frameworks/Sparkle.framework/$part" "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/$part"
done
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"

FEED="${FEED:-https://github.com/declarenucleaire/limits/releases/latest/download/appcast.xml}"
sed -e "s|@VERSION@|$VERSION|" -e "s|@FEED@|$FEED|" -e "s|@UPDATE_PUBLIC_KEY@|${UPDATE_PUBLIC_KEY:-}|" Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" "$WIDGET/Contents/Info.plist" >/dev/null
