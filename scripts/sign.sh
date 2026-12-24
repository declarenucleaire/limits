#!/bin/bash
# Signs Limits.app from the inside out. Usage: scripts/sign.sh <Limits.app> [identity]
# Without an identity it signs for this Mac only.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
APP="$1" IDENTITY="${2:-}" FRAMEWORK="$1/Contents/Frameworks/Sparkle.framework"
sign() { # what to sign, then anything else for codesign
  local item="$1"; shift
  if [ -n "$IDENTITY" ]; then codesign --force --options runtime --timestamp --sign "$IDENTITY" "$@" "$item"; else codesign --force --sign - "$@" "$item"; fi
}
sign "$FRAMEWORK/Versions/B/Autoupdate"
sign "$FRAMEWORK/Versions/B/Updater.app"
sign "$FRAMEWORK"
sign "$APP/Contents/PlugIns/LimitsWidget.appex" --entitlements "$HERE/Widget/Widget.entitlements"
sign "$APP"
codesign --verify --strict --deep "$APP"
