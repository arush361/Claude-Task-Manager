# Changelog

All notable changes to Claude-TM are documented here. This project follows
[Semantic Versioning](https://semver.org/).

## [0.5.0] - 2026-08-02

### Added
- **Error and unread states.** A failed tool call now shows a distinct red "error" state (sticky until you click into that session) instead of silently becoming a cheerful "Done"; a finished-but-unseen turn shows a green "unread" state that clears once you've opened the dropdown.
- **Tile Grid icon style**: an opt-in alternative to the single aggregated icon that shows every visible session as its own colored chip, with a configurable tile cap (1–20) and label mode (None / Project / Project + Status).
- **Precise jump-to-session** for Terminal.app and iTerm2: clicking a session now focuses that exact window/tab (matched by TTY, derived from the session's own pid), not just the app. Falls back to app-level focus for editors with no per-tab scripting API, or if the tab's since been closed.
- **Local usage/cost tracking**: a new "Usage" dropdown section shows today's and this month's tokens/estimated cost, a per-session cost breakdown, and an optional user-entered monthly budget shown as a rough percentage — all derived from local session data, no network calls.

### Changed
- The self-update check is disabled; this build has no release channel of its own.
