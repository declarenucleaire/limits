<div align="center">

<img src="Resources/icon.png" width="96" alt="">

# Limits

Your Claude limits in the Mac menu bar and on your desktop, and whether you'll run out before they reset.

<a href="https://github.com/declarenucleaire/limits/releases/latest/download/Limits.dmg"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/download-dark.svg"><img src="docs/download.svg" width="236" height="52" alt="Download for Mac"></picture></a>

Free. macOS 14 or later, Apple silicon and Intel. Signed and notarized by Apple.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
  <img src="docs/screenshot-light.png" width="720" alt="The Limits panel with bars for session, week and Fable, saying Fable runs out early at this pace, beside three desktop widgets showing the same limits as circles, as bars, and as one big number">
</picture>

</div>

## Install

1. Download **Limits.dmg** and open it.
2. Drag **Limits** into **Applications**.
3. Open Limits. It lives in your menu bar, with no Dock icon, and shows you where the first time.

You need a paid Claude plan and [Claude Code](https://code.claude.com/docs/en/setup). If Claude Code isn't on your Mac, Limits offers to install it and helps you sign in.

## What it shows

- **Three bars, always in the same order:** session, week and Fable. If your plan has no separate Fable limit, you'll see two.
- **A line on each bar for time passed.** Fill below the line means you're fine.
- **One sentence that sums it up,** such as "On track" or "At this pace, Fable runs out Thu 3 AM".
- **The menu bar icon you like:** bars, a battery, circles with numbers inside, or just the numbers.
- **Alerts, if you want them:** when you're on course to run out, when a limit is used up, and when it resets.

The estimate assumes you'll carry on at your average rate so far, so a busy morning can look worse than it is.

## On your desktop

Right-click the desktop, choose **Edit Widgets**, search for **Limits**, and drag one out:

- **Bars:** the same bars as the panel. The medium size adds the reset times and the summary.
- **Circles:** a circle for each limit, with when it resets or runs out.
- **One to watch:** only the limit that will run out first, or the fullest one if you're on track.

Click a widget to open the panel.

The numbers come from the app, so keep Limits running. If it hasn't been able to check for an hour, the widget fades and says how old its numbers are.

## Update

When a new version is out, a button appears in the panel. Click it, and Limits updates itself and restarts. To look for one yourself, click **Check for updates** in settings.

On 1.0.3 or earlier, update by hand this once: download the new version, quit Limits, and drag the new one into Applications.

## If something's not right

- **No icon in the menu bar:** it may be hidden behind the notch or by other icons. Quit a menu bar app you don't need. On macOS 26 or later, also check that Limits is allowed in **System Settings > Menu Bar**.
- **"Couldn't update":** check your internet connection. Limits keeps the last numbers and tries again by itself.
- **No alerts:** check that Limits is allowed in **System Settings > Notifications**.

Still stuck? [Open an issue](https://github.com/declarenucleaire/limits/issues/new/choose).

## Accessibility

Every bar and control has a VoiceOver description, and warnings are always written in words as well as shown in color. Limits follows your Mac's settings for Reduce Motion, Increase Contrast and Differentiate Without Color. If something is hard to use, please [open an issue](https://github.com/declarenucleaire/limits/issues/new/choose).

## Privacy

Limits asks Claude Code for your usage every few minutes, which uses none of your limits. It never reads or stores your login, and sends your usage nowhere. The last numbers are kept in a small file on your Mac for the desktop widget.

Once a day it asks GitHub whether there is a new version. That sends nothing about you or your usage, and you can turn it off in settings.

## Remove

Turn off **Start at login** in settings, quit Limits, then drag it from Applications to the Trash.

## For developers

To build it yourself you need Xcode or Apple's command line tools:

```
git clone https://github.com/declarenucleaire/limits.git
cd limits
bash build.sh
```

| Path | What it does |
| --- | --- |
| `Sources/Core.swift` | Reads the report, works out pace, words and alerts |
| `Sources/ClaudeCode.swift` | Finds Claude Code and runs it |
| `Sources/App.swift` | Menu bar icon, panel and settings |
| `Sources/Updater.swift` | Shows updates in the panel. [Sparkle](https://sparkle-project.org) downloads, verifies and installs them |
| `Sources/Look.swift` | The colors and bar that the panel and widget share |
| `Widget/` | The desktop widgets |
| `Tests/` | Logic checks, and the code that draws the screenshots |
| `scripts/` | Makes the app bundle, the download and the screenshots |
| `CHANGELOG.md` | What changed in each version |
| `docs/RELEASING.md` | How to publish a new version |

The numbers come from `claude -p /usage --output-format stream-json --verbose`. Anthropic marks that report as experimental, so a Claude Code update could change it. If that happens, Limits says it couldn't read your limits rather than guessing.

---

[MIT license](LICENSE). Limits is a personal project and isn't affiliated with Anthropic.
