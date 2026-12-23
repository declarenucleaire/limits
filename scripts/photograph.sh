#!/bin/bash
# Photographs the download's window as Finder really shows it, in light and dark mode. For the build machine:
# it switches the Mac's appearance. Usage: scripts/photograph.sh <Limits.dmg> <folder>
set -uo pipefail
mkdir -p "$2"
hdiutil detach /Volumes/Limits -quiet 2>/dev/null
for look in light dark; do
  if [ $look = dark ]; then defaults write -g AppleInterfaceStyle Dark; else defaults delete -g AppleInterfaceStyle 2>/dev/null; fi
  killall Finder; sleep 4
  hdiutil attach "$1" -quiet
  open /Volumes/Limits; sleep 6
  screencapture -x "$2/installer-$look.png" || echo "No picture for $look"
  hdiutil detach /Volumes/Limits -quiet || hdiutil detach /Volumes/Limits -force -quiet
done
