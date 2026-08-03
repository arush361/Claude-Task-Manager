import Foundation

struct UsageTotals {
    var inputTokens = 0
    var outputTokens = 0
    var cacheWrite5mTokens = 0
    var cacheWrite1hTokens = 0
    var cacheReadTokens = 0
    var costUSD: Double = 0
    var unpricedTokens = 0  // tokens from a model with no ModelPricing entry; cost intentionally omitted, not guessed

    var totalTokens: Int { inputTokens + outputTokens + cacheWrite5mTokens + cacheWrite1hTokens + cacheReadTokens }

    mutating func add(_ turn: TurnUsage) {
        inputTokens += turn.inputTokens
        outputTokens += turn.outputTokens
        cacheWrite5mTokens += turn.cacheWrite5mTokens
        cacheWrite1hTokens += turn.cacheWrite1hTokens
        cacheReadTokens += turn.cacheReadTokens
        guard let rate = ModelPricing.rate(forModel: turn.model) else {
            unpricedTokens += turn.inputTokens + turn.outputTokens + turn.cacheWrite5mTokens
                + turn.cacheWrite1hTokens + turn.cacheReadTokens
            return
        }
        let perTok = 1_000_000.0
        costUSD += Double(turn.inputTokens) / perTok * rate.inputPerMTok
        costUSD += Double(turn.outputTokens) / perTok * rate.outputPerMTok
        costUSD += Double(turn.cacheWrite5mTokens) / perTok * rate.cacheWrite5mPerMTok
        costUSD += Double(turn.cacheWrite1hTokens) / perTok * rate.cacheWrite1hPerMTok
        costUSD += Double(turn.cacheReadTokens) / perTok * rate.cacheReadPerMTok
    }
}

// Aggregates local usage from every session's transcript: per-session lifetime totals, plus
// rolling "today" and "this month" totals (local calendar). All figures come from re-deriving
// token counts already present in Claude Code's own transcript files — nothing is estimated from
// process time or guessed, only the dollar cost is an estimate (see ModelPricing).
final class UsageStore {
    private let parser = UsageParser()
    private(set) var perSession: [String: UsageTotals] = [:]  // sessionId -> lifetime totals
    private(set) var today = UsageTotals()
    private(set) var thisWeek = UsageTotals()
    private(set) var thisMonth = UsageTotals()
    private var todayKey = UsageStore.dayKey(for: Date())
    private var weekKey = UsageStore.weekKey(for: Date())
    private var monthKey = UsageStore.monthKey(for: Date())

    // Call once per poll tick per live session with a known transcript path; cheap no-op if the
    // transcript hasn't grown since the last call.
    func poll(sessionId: String, transcriptPath: String) {
        rolloverIfNeeded()
        let turns = parser.newUsage(transcriptPath: transcriptPath)
        guard !turns.isEmpty else { return }
        var session = perSession[sessionId] ?? UsageTotals()
        for turn in turns {
            session.add(turn)
            // The first-ever poll of a transcript (fresh launch, crash-relaunch, resumed session)
            // returns its whole history, not just what happened "now" -- only fold a turn into
            // today/week/month if it actually occurred in that period, so a resumed multi-day
            // session doesn't dump its past cost into today's total.
            if UsageStore.dayKey(for: turn.timestamp) == todayKey { today.add(turn) }
            if UsageStore.weekKey(for: turn.timestamp) == weekKey { thisWeek.add(turn) }
            if UsageStore.monthKey(for: turn.timestamp) == monthKey { thisMonth.add(turn) }
        }
        perSession[sessionId] = session
    }

    private func rolloverIfNeeded() {
        let now = Date()
        let d = UsageStore.dayKey(for: now)
        if d != todayKey { todayKey = d; today = UsageTotals() }
        let w = UsageStore.weekKey(for: now)
        if w != weekKey { weekKey = w; thisWeek = UsageTotals() }
        let m = UsageStore.monthKey(for: now)
        if m != monthKey { monthKey = m; thisMonth = UsageTotals() }
    }

    private static func dayKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    private static func weekKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(c.yearForWeekOfYear ?? 0)-W\(c.weekOfYear ?? 0)"
    }
    private static func monthKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)"
    }
}
