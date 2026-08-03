import Foundation

struct TurnUsage {
    let model: String
    let timestamp: Date
    let inputTokens: Int
    let outputTokens: Int
    let cacheWrite5mTokens: Int
    let cacheWrite1hTokens: Int
    let cacheReadTokens: Int
}

// Incrementally tails a Claude Code transcript JSONL file for assistant-message usage records.
// Transcripts are append-only, so this remembers a byte offset per path and only reads what's
// new since the last call — re-reading a multi-MB transcript from scratch on every 0.4s poll tick
// would be wasteful and would grow linearly worse over a long session.
final class UsageParser {
    private var offsets: [String: UInt64] = [:]  // transcript path -> bytes already consumed

    // Transcript timestamps are ISO 8601 with fractional seconds, e.g. "2026-08-03T01:04:40.813Z".
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    // Returns any new turns' usage appended since the last call for this path. Safe to call
    // repeatedly and cheap to no-op when the file hasn't grown.
    func newUsage(transcriptPath: String) -> [TurnUsage] {
        guard !transcriptPath.isEmpty, let fh = FileHandle(forReadingAtPath: transcriptPath) else { return [] }
        defer { try? fh.close() }
        let size = (try? fh.seekToEnd()) ?? 0
        var start = offsets[transcriptPath] ?? 0
        if size < start { start = 0 }  // file was truncated/rotated: restart from 0
        guard size > start else { offsets[transcriptPath] = start; return [] }
        try? fh.seek(toOffset: start)
        guard let data = try? fh.readToEnd(), !data.isEmpty else { offsets[transcriptPath] = start; return [] }

        // A poll can land mid-write of the final line (Claude Code appends the newline last), so
        // only consume up through the last complete line and leave any trailing partial line for
        // the next call.
        guard let lastNewline = data.lastIndex(of: 0x0A) else {
            offsets[transcriptPath] = start  // nothing complete yet; retry the whole chunk next time
            return []
        }
        offsets[transcriptPath] = start + UInt64(lastNewline) + 1
        let complete = data[..<data.index(after: lastNewline)]
        guard let text = String(data: complete, encoding: .utf8) else { return [] }

        var turns: [TurnUsage] = []
        for line in text.split(separator: "\n") {
            guard let lineData = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  obj["type"] as? String == "assistant",
                  let message = obj["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any] else { continue }
            let model = message["model"] as? String ?? ""
            // Fall back to "now" only for the rare line missing/malformed timestamp -- every
            // transcript line Claude Code writes carries one, so this keeps the day/month bucketing
            // correct without silently dropping the turn's tokens from every total.
            let timestamp = (obj["timestamp"] as? String).flatMap(UsageParser.isoFormatter.date) ?? Date()
            let cacheCreation = usage["cache_creation"] as? [String: Any]
            let cw5 = (cacheCreation?["ephemeral_5m_input_tokens"] as? NSNumber)?.intValue
            let cw1h = (cacheCreation?["ephemeral_1h_input_tokens"] as? NSNumber)?.intValue
            // Pre-breakdown transcripts only have the combined cache_creation_input_tokens with no
            // TTL split; assume the 5m default tier rather than guessing 1h (Claude Code only
            // opts into 1h caching explicitly, so 5m is the common case for older sessions).
            let combinedCacheWrite = (usage["cache_creation_input_tokens"] as? NSNumber)?.intValue ?? 0
            let (finalCw5, finalCw1h) = (cw5 != nil || cw1h != nil) ? (cw5 ?? 0, cw1h ?? 0) : (combinedCacheWrite, 0)
            turns.append(TurnUsage(
                model: model,
                timestamp: timestamp,
                inputTokens: (usage["input_tokens"] as? NSNumber)?.intValue ?? 0,
                outputTokens: (usage["output_tokens"] as? NSNumber)?.intValue ?? 0,
                cacheWrite5mTokens: finalCw5,
                cacheWrite1hTokens: finalCw1h,
                cacheReadTokens: (usage["cache_read_input_tokens"] as? NSNumber)?.intValue ?? 0
            ))
        }
        return turns
    }
}
