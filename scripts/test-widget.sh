#!/bin/bash
# Checks what can be checked of the desktop widget without a person: that macOS finds it and starts it, and that from
# inside its sandbox it can read the numbers the app saves. For the build machine: it installs Limits in Applications.
# Usage: scripts/test-widget.sh <Limits.dmg>
set -euo pipefail
DMG="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'pkill -f /Applications/Limits.app || true; rm -rf "$WORK"' EXIT
ID=io.github.declarenucleaire.limits.widget

# Reading and saving, in a small program with the same rules as the widget, and in one with the plain sandbox.
cat > "$WORK/main.swift" <<'SWIFT'
import Foundation
if CommandLine.arguments.contains("save") {
    print(Reading(limits: [.session: Limit(pct: 42, at: Date().addingTimeInterval(7200))], at: Date()).save() ? "saved" : "not saved")
} else {
    print(Reading.load()?.limits[.session].map { "read \($0.pct)" } ?? "nothing")
}
SWIFT
xcrun swiftc -swift-version 5 Sources/Core.swift "$WORK/main.swift" -o "$WORK/tool"
"$WORK/tool" save
plutil -remove 'com\.apple\.security\.temporary-exception\.files\.home-relative-path\.read-only' -o "$WORK/plain.entitlements" Widget/Widget.entitlements
for kind in widget plain; do
  mkdir -p "$WORK/$kind.app/Contents/MacOS"
  cp "$WORK/tool" "$WORK/$kind.app/Contents/MacOS/LimitsWidget"
  sed -e "s|@VERSION@|1.0.0|" -e "s|limits.widget|limits.test-$kind|" -e 's|XPC!|APPL|' Widget/Info.plist > "$WORK/$kind.app/Contents/Info.plist"
  plutil -remove NSExtension "$WORK/$kind.app/Contents/Info.plist"
done
codesign --force --sign - --entitlements Widget/Widget.entitlements "$WORK/widget.app"
codesign --force --sign - --entitlements "$WORK/plain.entitlements" "$WORK/plain.app"
got="$("$WORK/widget.app/Contents/MacOS/LimitsWidget")" control="$("$WORK/plain.app/Contents/MacOS/LimitsWidget")"
echo "With the widget's permission: $got. Without it: $control."
[ "$got" = "read 42" ] && [ "$control" = nothing ] || { echo "The widget couldn't read the numbers, or the sandbox wasn't on."; exit 1; }

pkill -x Limits || true
hdiutil detach /Volumes/Limits -force -quiet 2>/dev/null || true # a disk that is already open can't be opened again
hdiutil attach "$DMG" -nobrowse -quiet -mountpoint "$WORK/disk"
rm -rf /Applications/Limits.app
SINCE="$(date '+%Y-%m-%d %H:%M:%S')"
ditto "$WORK/disk/Limits.app" /Applications/Limits.app
hdiutil detach "$WORK/disk" -force -quiet || true
open /Applications/Limits.app
for i in $(seq 20); do pluginkit -m -v -i "$ID" | grep -q "$ID" && break; sleep 2; done
pluginkit -m -v -i "$ID" | grep "$ID" || { echo "macOS didn't find the widget."; exit 1; }
sleep 15
log show --start "$SINCE" --style compact --predicate '(process == "chronod" AND eventMessage CONTAINS "limits") OR process == "LimitsWidget"' > "$WORK/log" || true
grep -vE 'state-capture|networkAuth' "$WORK/log" | cut -c1-900 | sed -n 1,45p
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i limits && { echo "Something crashed."; exit 1; }
open limits://open # as a click on the widget does
sleep 3
pgrep -x Limits >/dev/null || { echo "Limits isn't running after a click on the widget."; exit 1; }
echo "macOS found the widget"
