#!/bin/bash
# Photographs the download's window as Finder really shows it, in light and dark mode. For the build machine:
# it switches the Mac's appearance. Usage: scripts/photograph.sh <Limits.dmg> <folder>
set -uo pipefail
mkdir -p "$2"
hdiutil detach /Volumes/Limits -quiet 2>/dev/null
for look in light dark; do
  [ $look = dark ] && dark=true || dark=false
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $dark"
  hdiutil attach "$1" -quiet
  for try in $(seq 12); do # Finder can be slow to start on a fresh machine
    osascript -e 'tell application "Finder"' -e activate -e 'open disk "Limits"' -e 'end tell' && break
    sleep 5
  done
  sleep 10 # build machines show dashed boxes where the icons go, however long this waits
  screencapture -x "$2/installer-$look.png" || echo "No picture for $look"
  osascript -e 'tell application "Finder" to close every window'
  hdiutil detach /Volumes/Limits -force -quiet
  sleep 2
done
