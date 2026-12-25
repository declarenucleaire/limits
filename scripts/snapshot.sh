#!/bin/bash
# Draws the app's screens to PNG files. Usage: scripts/snapshot.sh <folder>
set -euo pipefail
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -module-name Limits -D SNAPSHOT \
  -target "$(uname -m)-apple-macos14.0" Sources/Core.swift Sources/ClaudeCode.swift Sources/Look.swift Sources/App.swift Widget/Widget.swift Tests/Snapshot.swift -o "$WORK/snapshot"
# Pictures from around 2 PM, whatever the time is now. In these names, GMT-3 is three hours ahead.
AHEAD=$((14 - $(date -u +%-H)))
if [ $AHEAD -ge 0 ]; then ZONE="Etc/GMT-$AHEAD"; else ZONE="Etc/GMT+$((-AHEAD))"; fi
TZ="$ZONE" "$WORK/snapshot" "$OUT"
