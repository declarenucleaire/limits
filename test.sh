#!/bin/bash
# Checks the logic in Sources/Core.swift: reading the report, pace, wording and alerts.
set -euo pipefail
cd "$(dirname "$0")"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 5 Sources/Core.swift Tests/main.swift -o "$OUT/tests"
"$OUT/tests"
