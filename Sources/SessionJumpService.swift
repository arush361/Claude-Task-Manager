import Cocoa

// Precise window/tab focusing for Terminal.app and iTerm2, built on the TTY device each already
// exposes in its own scripting dictionary. This needs no new hook payload field: the TTY is
// derived purely from the claude process's pid (already tracked for liveness by StatusController),
// via `ps -o tty=`, so it works retroactively for sessions that started before this feature
// existed — nothing has to be captured at hook time.
enum SessionJumpService {

    // "ttys004" (the BSD name `ps` reports) -> "/dev/ttys004" (what Terminal.app's and iTerm2's
    // `tty` property return), or nil if the pid has no controlling terminal (already exited, or a
    // non-interactive/desktop-app session).
    static func ttyDevicePath(forPID pid: Int32) -> String? {
        guard pid > 0 else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-o", "tty=", "-p", "\(pid)"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        let raw = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty, raw != "??" else { return nil }  // "??" = no controlling terminal
        return "/dev/" + raw
    }

    // Brings the exact window/tab whose tty matches `ttyPath` to the front. Returns true on a
    // targeted focus; false means the caller should fall back to a plain "activate the app"
    // (whole-app focus only) — e.g. the tty no longer matches any open tab (closed since the
    // session started), the app isn't running, or it's an app with no such scripting support
    // (VS Code/Cursor's integrated terminal has no stable per-tab AppleScript API — best-effort
    // "activate app" is the ceiling there, same as before this feature existed).
    static func focusExactWindow(app: String, ttyPath: String) -> Bool {
        let script: String
        switch app {
        case "Terminal":
            script = """
            tell application "Terminal"
                activate
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "\(ttyPath)" then
                            set frontmost of w to true
                            set selected of t to true
                            return true
                        end if
                    end repeat
                end repeat
                return false
            end tell
            """
        case "iTerm":
            script = """
            tell application "iTerm2"
                activate
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "\(ttyPath)" then
                                select w
                                select t
                                select s
                                return true
                            end if
                        end repeat
                    end repeat
                end repeat
                return false
            end tell
            """
        default:
            return false  // no scriptable per-tab API for this app; caller falls back to `open -a`
        }
        guard let appleScript = NSAppleScript(source: script) else { return false }
        var error: NSDictionary?
        let result = appleScript.executeAndReturnError(&error)
        if let error = error {
            // Most common cause: the user hasn't granted the Automation ("app wants to control
            // Terminal/iTerm2") permission yet, or denied it. Falling back to `open -a` (below)
            // keeps jump-to-session working at the app level either way.
            NSLog("Claude-TM: jump-to-session AppleScript failed for \(app): \(error)")
            return false
        }
        return result.booleanValue
    }
}
