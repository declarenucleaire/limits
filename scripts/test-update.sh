#!/bin/bash
# Updates a real copy of Limits, the way it happens on someone's Mac, from a feed on this one.
# First with a tampered download, which must be refused, then with a good one. For the build machine: it quits Limits.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
SERVER=
trap 'kill $SERVER 2>/dev/null || true; pkill -f "$WORK/Applications/Limits.app" || true; rm -rf "$WORK"' EXIT
export UPDATE_KEY="$(openssl rand -base64 32)" ARCHS="$(uname -m)" # a key for this test alone
export FEED=http://127.0.0.1:8765/appcast.xml DOWNLOAD=http://127.0.0.1:8765/Limits.dmg
unset SIGN_IDENTITY NOTARY_KEY_FILE

mv dist "$WORK/kept" 2>/dev/null || true
VERSION=0.9.1 bash scripts/package.sh >/dev/null
mv dist "$WORK/feed"
[ -d "$WORK/kept" ] && mv "$WORK/kept" dist

UPDATE_PUBLIC_KEY="$(xcrun swift scripts/public-key.swift)"
export UPDATE_PUBLIC_KEY
APP="$WORK/Applications/Limits.app"
mkdir -p "$WORK/Applications"
VERSION=0.9.0 SWIFT_FLAGS="-D UPDATE_TEST" bash scripts/bundle.sh "$APP"
plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$APP/Contents/Info.plist"
bash scripts/sign.sh "$APP"
explain() { # what happened, when it goes wrong
  echo "Requests:"; cat "$WORK/requests"
  echo "Running:"; pgrep -fl Limits || true
  echo "Settings:"; defaults read io.github.declarenucleaire.limits || true
  echo "What the app said:"; cat "$WORK/said" || true
}
version() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist"; }

pkill -x Limits || true # a copy that is already open would be used instead of this one
python3 -m http.server 8765 --bind 127.0.0.1 --directory "$WORK/feed" 2>"$WORK/requests" & SERVER=$!
curl -fsS --retry 60 --retry-delay 1 --retry-connrefused -o /dev/null "$FEED" # it can take a while to start

echo "A tampered update:"
cp "$WORK/feed/Limits.dmg" "$WORK/good.dmg"
python3 - "$WORK/feed/Limits.dmg" <<'PY'
import sys
with open(sys.argv[1], "r+b") as f:
    f.seek(100000); byte = f.read(1); f.seek(100000); f.write(bytes([byte[0] ^ 1]))
PY
open -n --stderr "$WORK/said" "$APP"
sleep 30
grep -q 'GET /Limits.dmg' "$WORK/requests" || { explain; echo "It never downloaded the update, so this proves nothing."; exit 1; }
[ "$(version)" = 0.9.0 ] || { echo "It installed a tampered update!"; exit 1; }
echo "  refused, still $(version)"
pkill -f "$APP" || true
sleep 3

echo "A good update:"
cp "$WORK/good.dmg" "$WORK/feed/Limits.dmg"
open -n --stderr "$WORK/said" "$APP"
for i in $(seq 40); do [ "$(version 2>/dev/null)" = 0.9.1 ] && break; sleep 2; done
[ "$(version)" = 0.9.1 ] || { explain; echo "It didn't update."; exit 1; }
codesign --verify --strict --deep "$APP"
for i in $(seq 15); do pgrep -f "$APP/Contents/MacOS/Limits" >/dev/null && break; sleep 2; done
pgrep -f "$APP/Contents/MacOS/Limits" >/dev/null || { echo "It updated but didn't open again."; exit 1; }
echo "  updated to $(version) and running again"
