# Limits

<img src="Resources/icon.png" width="96" alt="Limits icon: three bars filled to different heights">

A small Mac menu bar app that shows how much of your Claude limits you've used, and whether you'll run out before they reset.

- Three bars, always in the same order: **session**, **week** and **Fable**.
- A line on each bar shows how much of the time has passed. Fill below the line means you're fine.
- One sentence sums it up, such as "On track" or "At this pace, Fable runs out Thu 3 AM".
- Optional alerts when you're on course to run out, when a limit is used up, and when it resets.
- No Dock icon.

## Install

You need macOS 14 or later, Xcode or Apple's command line tools, [Claude Code](https://code.claude.com/docs/en/setup), and a paid Claude plan.

From the project folder:

```
bash build.sh
```

This builds Limits on your Mac, puts it in Applications and opens it. Run it again to update.

## How it works

Every few minutes Limits runs Claude Code's own usage command and reads the structured report:

```
claude -p /usage --output-format stream-json --verbose
```

This uses none of your limits. Limits never reads or stores your login, and sends your usage nowhere. Anthropic marks this report as experimental, so a Claude Code update could change it. If that happens, Limits says it couldn't read your limits rather than guessing.

The pace estimate assumes you'll carry on at your average rate so far, so a busy morning can look worse than it is.

## Code

| File | What it does |
| --- | --- |
| `Sources/Core.swift` | Reads the report, works out pace, words and alerts |
| `Sources/App.swift` | Menu bar icon, panel and settings |
| `build.sh` | Builds and installs the app |
| `test.sh` | Checks the logic in `Core.swift` |

## Remove

Turn off **Start at login** in settings, quit Limits, then drag it from Applications to the Trash.

Limits is a personal project and isn't affiliated with Anthropic.
