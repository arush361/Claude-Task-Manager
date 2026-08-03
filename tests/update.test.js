const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const test = require("node:test");

const updatePath = path.resolve(__dirname, "../hooks/update.js");

const mkHome = () => fs.mkdtempSync(path.join(os.tmpdir(), "claude-status-bar-update-test-"));

const runHook = (home, event, payload) =>
  execFileSync(process.execPath, [updatePath, event], {
    env: { ...process.env, HOME: home },
    input: JSON.stringify(payload),
    stdio: ["pipe", "pipe", "pipe"],
  });

const readState = (home, sessionId) =>
  JSON.parse(fs.readFileSync(path.join(home, ".claude", "statusbar", "state.d", sessionId + ".json"), "utf8"));

test("prompt -> pre -> post(success) walks thinking/tool/thinking", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-happy";

  runHook(home, "prompt", { session_id: sid, cwd: "/tmp/proj" });
  assert.equal(readState(home, sid).state, "thinking");

  runHook(home, "pre", { session_id: sid, cwd: "/tmp/proj", tool_name: "Bash" });
  const afterPre = readState(home, sid);
  assert.equal(afterPre.state, "tool");
  assert.equal(afterPre.label, "Running command");

  runHook(home, "post", {
    session_id: sid, cwd: "/tmp/proj", tool_name: "Bash",
    tool_response: { stdout: "ok", stderr: "", is_error: false },
  });
  assert.equal(readState(home, sid).state, "thinking");
});

test("a failed tool call moves the session to error, and Stop does not clear it", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-error";

  runHook(home, "prompt", { session_id: sid, cwd: "/tmp/proj" });
  runHook(home, "pre", { session_id: sid, cwd: "/tmp/proj", tool_name: "Bash" });
  runHook(home, "post", {
    session_id: sid, cwd: "/tmp/proj", tool_name: "Bash",
    tool_response: { stdout: "", stderr: "command not found", is_error: true },
  });
  const afterError = readState(home, sid);
  assert.equal(afterError.state, "error");
  assert.equal(afterError.label, "Bash failed");

  // Sticky: a plain Stop right after must not paper over the failure with "Done".
  runHook(home, "stop", { session_id: sid, cwd: "/tmp/proj" });
  assert.equal(readState(home, sid).state, "error");
});

test("a fresh prompt overrides a sticky error (the user knowingly moved on)", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-recover";

  runHook(home, "pre", { session_id: sid, cwd: "/tmp/proj", tool_name: "Write" });
  runHook(home, "post", {
    session_id: sid, cwd: "/tmp/proj", tool_name: "Write",
    tool_response: { success: false },
  });
  assert.equal(readState(home, sid).state, "error");

  runHook(home, "prompt", { session_id: sid, cwd: "/tmp/proj" });
  assert.equal(readState(home, sid).state, "thinking");
});

test("Stop with no prior error lands on unread, not error", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-clean-stop";

  runHook(home, "prompt", { session_id: sid, cwd: "/tmp/proj" });
  runHook(home, "stop", { session_id: sid, cwd: "/tmp/proj" });
  const after = readState(home, sid);
  assert.equal(after.state, "unread");
  assert.equal(after.label, "Done");
});

test("toolFailed recognizes multiple observed tool_response error shapes", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const shapes = [
    { tool_response: { is_error: true } },
    { tool_response: { isError: true } },
    { tool_response: { success: false } },
    { tool_response: { error: "boom" } },
    { tool_response: { error: { message: "boom" } } },
    { tool_error: "boom" },
  ];
  shapes.forEach((extra, i) => {
    const sid = "sess-shape-" + i;
    runHook(home, "post", { session_id: sid, cwd: "/tmp/proj", tool_name: "Bash", ...extra });
    assert.equal(readState(home, sid).state, "error", `shape #${i} should be detected as an error`);
  });
});

test("a benign tool_response (no error fields) never trips the error detector", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-benign";
  runHook(home, "post", {
    session_id: sid, cwd: "/tmp/proj", tool_name: "Read",
    tool_response: { content: "file contents", is_error: false },
  });
  assert.equal(readState(home, sid).state, "thinking");
});

test("a non-permission Notification is ignored (icon must not park on it)", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-notify";
  runHook(home, "prompt", { session_id: sid, cwd: "/tmp/proj" });
  runHook(home, "notify", { session_id: sid, cwd: "/tmp/proj", message: "Claude is waiting for your input" });
  // state unchanged from the prior "thinking" write (the notify handler returns early)
  assert.equal(readState(home, sid).state, "thinking");
});

test("a permission-prompt Notification sets state to permission", (t) => {
  const home = mkHome();
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const sid = "sess-permission";
  runHook(home, "notify", { session_id: sid, cwd: "/tmp/proj", notification_type: "permission_prompt", message: "May I run this command?" });
  assert.equal(readState(home, sid).state, "permission");
});
