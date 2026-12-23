#!/bin/bash
# Photographs the download's window as Finder really shows it, in light and dark mode. For the build machine:
# it switches the Mac's appearance. Usage: scripts/photograph.sh <Limits.dmg> <folder>
set -uo pipefail
mkdir -p "$2"
hdiutil detach /Volumes/Limits -quiet 2>/dev/null
for look in light dark; do
  [ $look = dark ] && dark=true || dark=false
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $dark" ||
    if $dark; then defaults write -g AppleInterfaceStyle Dark; else defaults delete -g AppleInterfaceStyle; fi
  killall Finder; sleep 5
  hdiutil attach "$1" -quiet
  for try in 1 2 3 4 5 6; do open /Volumes/Limits && break; sleep 5; done
  sleep 6
  screencapture -x "$2/installer-$look.png" || echo "No picture for $look"
  hdiutil detach /Volumes/Limits -force -quiet
done
