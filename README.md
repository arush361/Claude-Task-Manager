# Claude-TM

A lightweight macOS menu bar app for Claude Code. No window, no dock icon -- it lives quietly in
your menu bar and shows what every Claude Code session is doing, right now, across every terminal
and the desktop app.

## Features

- **Live status at a glance** -- thinking, running a tool, awaiting your permission, errored, or
  done, with a live elapsed-time clock for the current turn.
- **Five-state model** -- beyond the basics, sessions also surface **error** (a tool call failed,
  stays flagged until you click into that session) and **unread** (a turn finished and you haven't
  looked yet, clears when you open the dropdown).
- **Multi-session aware** -- running several sessions at once (multiple terminals, or a terminal
  plus the desktop app) surfaces the one that needs you most: a session awaiting permission is
  never buried behind one that's just thinking. The dropdown lists every live session.
- **Tile Grid icon mode** -- an alternative to the single aggregated icon that shows every session
  as its own colored chip in the menu bar, with a configurable tile count and label style.
- **Jump straight to a session** -- click a session in the dropdown to bring its exact terminal
  window/tab to the front (Terminal.app and iTerm2), or the desktop app for a Code-tab session.
- **Local usage & cost tracking** -- a running total of today's and this month's token usage and
  estimated cost, a per-session breakdown, and an optional monthly budget shown as a rough
  percentage. Computed entirely from local session data; nothing is uploaded anywhere.
- **Customizable look** -- three animation styles (a spark, a terminal glyph spinner, or a walking
  pixel-art crab), adaptive or accent icon coloring, an optional playful "thinking word" rotation,
  and a configurable completion chime.
- **Zero-babysitting lifecycle** -- it launches itself the moment a Claude Code session starts and
  quits on its own when none are running. Nothing to manage.
- **Local-first** -- no accounts, no servers, no telemetry, no network calls. State is read from
  Claude Code's own hook events and session files on disk.

## Install

Build from source:

```bash
git clone <this-repo-url>
cd <this-repo>
./build.sh
open "build/Claude-TM.app"
```

The first launch wires up the required Claude Code hooks automatically (merged additively into
`~/.claude/settings.json`, with a backup made first). After that it starts itself whenever Claude
Code runs.

> [!IMPORTANT]
> **Updated (or installed) mid-session?** Sessions already open appear the next time they do
> something (a prompt or a tool call). Starting a new `claude` session also works.

## Permissions

- **None required for the base experience.**
- **Automation (one-time prompt)** -- the first time you click a session running in Terminal.app or
  iTerm2, macOS asks whether this app can control that terminal, needed to focus the exact
  window/tab. Decline it and jump-to-session still works at the app level.

## Requirements

- macOS 12+
- [Claude Code](https://claude.com/claude-code) (CLI or the Desktop app)
- Node.js (for the hook scripts only; the app itself has no other runtime dependency)

## Troubleshooting

See [Troubleshooting](TROUBLESHOOTING.md) -- most odd-looking behavior (icon not appearing right
away, disappearing on its own) is expected, not a bug.

## Uninstall

```bash
node "/Applications/Claude-TM.app/Contents/Resources/uninstall.js"   # removes only its hooks
```

Then drag the app to the Trash.

## License

MIT -- see [LICENSE](LICENSE).
