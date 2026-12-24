#!/bin/bash
# Draws the app's screens to PNG files. Usage: scripts/snapshot.sh <folder>
set -euo pipefail
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -module-name Limits -D SNAPSHOT \
  -target "$(uname -m)-apple-macos14.0" Sources/Core.swift Sources/ClaudeCode.swift Sources/Look.swift Sources/App.swift Widget/Widget.swift Tests/Snapshot.swift -o "$WORK/snapshot"
TZ=America/Los_Angeles "$WORK/snapshot" "$OUT" # afternoon in the pictures, whatever time the build machine keeps
