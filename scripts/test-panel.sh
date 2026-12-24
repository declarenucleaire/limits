#!/bin/bash
# Checks that the open panel keeps pointing at the middle of the icon when the icon changes width.
# For the build machine: it quits Limits.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'pkill -f "$WORK/Limits.app" || true; rm -rf "$WORK"' EXIT
pkill -x Limits || true
ARCHS="$(uname -m)" SWIFT_FLAGS="-D PANEL_TEST" bash scripts/bundle.sh "$WORK/Limits.app"
bash scripts/sign.sh "$WORK/Limits.app" 2>/dev/null
open -n -W --stderr "$WORK/said" "$WORK/Limits.app"
grep PANEL "$WORK/said" || { cat "$WORK/said"; echo "The panel never opened."; exit 1; }
[ "$(grep -c PANEL "$WORK/said")" = 6 ] || { echo "Not every style was tried."; exit 1; }
if grep PANEL "$WORK/said" | grep -vqE 'off by -?[01]$'; then echo "The panel isn't centered on the icon."; exit 1; fi
