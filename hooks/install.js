#!/usr/bin/env node
// Installs the status-bar hooks into ~/.claude/settings.json (merging, never
// clobbering existing hooks) and copies update.js to ~/.claude/statusbar/.
// Re-runnable: existing status-bar hooks are stripped before re-adding.

const fs = require("fs");
const os = require("os");
const path = require("path");
const cp = require("child_process");

const home = os.homedir();
const sbDir = path.join(home, ".claude", "statusbar");
const MARKER = sbDir; // every hook command we add points inside this dir
const updateDest = path.join(sbDir, "update.js");
const lifecycleDest = path.join(sbDir, "lifecycle.js");
const settingsPath = path.join(home, ".claude", "settings.json");

fs.mkdirSync(sbDir, { recursive: true });
fs.rmSync(path.join(sbDir, "watcher.sh"), { force: true });
// Retire pre-multi-session artifacts (single global state + empty liveness markers).
fs.rmSync(path.join(sbDir, "state.json"), { force: true });
fs.rmSync(path.join(sbDir, "sessions.d"), { recursive: true, force: true });
fs.copyFileSync(path.join(__dirname, "update.js"), updateDest);
fs.copyFileSync(path.join(__dirname, "lifecycle.js"), lifecycleDest);

// A stale Homebrew node (a dependency like llhttp got swapped out from under it without
// re-linking node itself) leaves a binary that's still +x but dyld-crashes on launch. A hook
// command that just does `PATH="/opt/homebrew/bin:..." node ...` picks that broken one every
// single time it fires — silently, since a hook's stderr isn't surfaced anywhere a user would
// see it — so the app never gets any session state at all, and this is not hypothetical: it's
// the exact state of /opt/homebrew/bin/node on at least one real machine this shipped to.
//
// Resolve every candidate that ACTUALLY WORKS once here (install time, not per-hook-invocation —
// this runs rarely, so the `--version` spawns per candidate are cheap here in a way they would
// not be if repeated on every tool call) and bake all of them into the hook command as `[ -x ] &&
// exec` tries in priority order. Falling through past a validated candidate only costs a cheap
// existence check, not a re-spawn, so trying several is nearly free. The unvalidated PATH-search
// line stays as the absolute last resort for the case where every validated candidate has since
// vanished (e.g. uninstalled) — at that point there's nothing better left to try.
function findWorkingNodes() {
  const candidates = [
    "/opt/homebrew/bin/node",
    "/usr/local/bin/node",
    "/usr/bin/node",
    path.join(home, ".volta", "bin", "node"),
    path.join(home, ".asdf", "shims", "node"),
  ];
  try {
    const nvmDir = path.join(home, ".nvm", "versions", "node");
    for (const v of fs.readdirSync(nvmDir).sort().reverse()) {
      candidates.push(path.join(nvmDir, v, "bin", "node"));
    }
  } catch {}
  const validated = [];
  for (const c of candidates) {
    try {
      fs.accessSync(c, fs.constants.X_OK);
      cp.execFileSync(c, ["--version"], { stdio: "ignore" });
      validated.push(c);
    } catch {}
  }
  return validated;
}
const workingNodes = findWorkingNodes();

const shellQuote = (value) => `'${value.replace(/'/g, `'\\''`)}'`;
const quotedMarkerPrefix = shellQuote(MARKER).slice(0, -1);
const isOurs = (command) =>
  command.includes(MARKER) || command.includes(quotedMarkerPrefix);
const withFallback = (dest, evt) => {
  const script = `${shellQuote(dest)} ${evt}`;
  const legacy = `PATH="/opt/homebrew/bin:/usr/local/bin\${PATH:+:$PATH}" node ${script}`;
  const tries = workingNodes.map((n) => `[ -x ${shellQuote(n)} ] && exec ${shellQuote(n)} ${script}`);
  return [...tries, legacy].join("; ");
};
const cmd = (evt) => withFallback(updateDest, evt);
const life = (evt) => withFallback(lifecycleDest, evt);

let settings = {};
if (fs.existsSync(settingsPath)) {
  settings = JSON.parse(fs.readFileSync(settingsPath, "utf8"));
  const bak = settingsPath + ".bak-statusbar";
  if (!fs.existsSync(bak)) fs.copyFileSync(settingsPath, bak);
}
settings.hooks = settings.hooks || {};

const stripOurs = (arr) =>
  (arr || [])
    .map((entry) => ({
      ...entry,
      hooks: (entry.hooks || []).filter((h) => !isOurs(h.command || "")),
    }))
    .filter((entry) => (entry.hooks || []).length > 0);

const addUnmatched = (evt, command) => {
  settings.hooks[evt] = stripOurs(settings.hooks[evt]);
  settings.hooks[evt].push({ hooks: [{ type: "command", command }] });
};
const addMatched = (evt, command) => {
  settings.hooks[evt] = stripOurs(settings.hooks[evt]);
  settings.hooks[evt].push({ matcher: "*", hooks: [{ type: "command", command }] });
};

// Status hooks (drive the animation/label)
addUnmatched("UserPromptSubmit", cmd("prompt"));
addMatched("PreToolUse", cmd("pre"));
addMatched("PostToolUse", cmd("post"));
addUnmatched("Notification", cmd("notify"));
addMatched("PermissionRequest", cmd("permreq"));
addUnmatched("Stop", cmd("stop"));
// Lifecycle hooks (launch the app on open; the app quits itself when no longer needed)
addUnmatched("SessionStart", life("start"));
addUnmatched("SessionEnd", life("end"));

fs.writeFileSync(settingsPath, JSON.stringify(settings, null, 2) + "\n");
console.log("Installed status-bar hooks into", settingsPath);
console.log("Scripts:", updateDest, "and", lifecycleDest);
console.log("Backup (first run only):", settingsPath + ".bak-statusbar");
