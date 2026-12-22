#!/bin/bash
# Builds Limits from this folder and installs it in Applications, for people who want to change the code.
# Run it in Terminal:  bash build.sh
# Everyone else should download it from the Releases page.
set -euo pipefail
cd "$(dirname "$0")"

OLD="$HOME/Applications/Limits.app" # where an early version of this script put it
APP="/Applications/Limits.app"
[ -w /Applications ] || APP="$OLD"  # on a Mac where only an administrator can add apps

[ "$(uname)" = Darwin ] || { echo "This builds a Mac app, so it has to run on a Mac."; exit 1; }
if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then echo "Limits needs macOS 14 or later."; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's Swift compiler isn't ready. Open Xcode once and accept its terms, or run: xcode-select --install"
  exit 1
fi
ours() {
  case "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true)" in
    io.github.declarenucleaire.limits | local.limits.native) return 0 ;;
    *) return 1 ;;
  esac
}
if [ -e "$APP" ] && ! ours "$APP"; then
  echo "There is already a different app at $APP, so nothing was changed. Move it and run this again."
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
echo "Building Limits (this takes about a minute)…"
bash scripts/bundle.sh "$WORK/Limits.app"
codesign --force --sign - "$WORK/Limits.app" 2>/dev/null

# Swap in the new version only now that it has built.
pkill -f "$APP/Contents/MacOS/Limits" 2>/dev/null || true
mkdir -p "$(dirname "$APP")"
rm -rf "$APP"
mv "$WORK/Limits.app" "$APP"
if [ "$OLD" != "$APP" ] && ours "$OLD"; then # this app's own earlier copy, so there is only one
  pkill -f "$OLD/Contents/MacOS/Limits" 2>/dev/null || true
  rm -rf "$OLD"
fi
sleep 1
open "$APP"
echo "Done. Limits is in your menu bar, and the app is in $APP"
