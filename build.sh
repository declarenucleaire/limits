#!/bin/bash
# Builds Limits, a menu bar app for your Claude limits, and installs it in your Applications folder.
# Run it in Terminal:  bash build.sh
# It needs Xcode or Apple's command line tools. It never asks for your password and changes nothing
# outside Limits.app and a temporary folder that it deletes.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

OLD="$HOME/Applications/Limits.app" # where the first version of this script put it
APP="/Applications/Limits.app"
[ -w /Applications ] || APP="$OLD"  # on a Mac where only an administrator can add apps
ID="local.limits.native"

[ "$(uname)" = Darwin ] || { echo "This builds a Mac app, so it has to run on a Mac."; exit 1; }
if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then echo "Limits needs macOS 14 or later."; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's Swift compiler isn't ready. Open Xcode once and accept its terms, or run: xcode-select --install"
  exit 1
fi
ours() { [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true)" = "$ID" ]; }
if [ -e "$APP" ] && ! ours "$APP"; then
  echo "There is already a different app at $APP, so nothing was changed. Move it and run this again."
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
NEW="$WORK/Limits.app"
mkdir -p "$NEW/Contents/MacOS" "$NEW/Contents/Resources" "$WORK/icon.iconset"

cat > "$NEW/Contents/Info.plist" <<PLIST_END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Limits</string>
<key>CFBundleDisplayName</key><string>Limits</string>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleExecutable</key><string>Limits</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST_END

echo "Building Limits (this takes about a minute)…"
if ! xcrun --sdk macosx swiftc -O -swift-version 5 -parse-as-library -module-name Limits \
  -target "$(uname -m)-apple-macos14.0" "$HERE/Sources/Core.swift" "$HERE/Sources/App.swift" \
  -o "$NEW/Contents/MacOS/Limits" 2> "$WORK/log"; then
  echo
  echo "The build didn't finish. The errors were:"
  echo
  grep -A4 'error:' "$WORK/log" | head -80 || true
  tail -5 "$WORK/log"
  exit 1
fi

# The icon is only decoration, so a problem with it doesn't stop the build.
if [ -f "$HERE/Resources/icon.png" ]; then
  for s in 16 32 128 256 512; do
    sips -z $s $s "$HERE/Resources/icon.png" --out "$WORK/icon.iconset/icon_${s}x${s}.png" >/dev/null 2>&1 || true
    sips -z $((s * 2)) $((s * 2)) "$HERE/Resources/icon.png" --out "$WORK/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null 2>&1 || true
  done
  iconutil -c icns "$WORK/icon.iconset" -o "$NEW/Contents/Resources/AppIcon.icns" 2>/dev/null || true
fi

codesign --force --sign - "$NEW" 2>/dev/null

# Swap in the new version only now that it has built.
pkill -f "$APP/Contents/MacOS/Limits" 2>/dev/null || true
mkdir -p "$(dirname "$APP")"
rm -rf "$APP"
mv "$NEW" "$APP"
if [ "$OLD" != "$APP" ] && ours "$OLD"; then # this app's own earlier copy, so there is only one
  pkill -f "$OLD/Contents/MacOS/Limits" 2>/dev/null || true
  rm -rf "$OLD"
fi
sleep 1
open "$APP"
echo "Done. Limits is in your menu bar, and the app is in $APP"
