import Foundation

// Public makers for the plan's records (their synthesized initialisers are internal), so the plan and session actions (target Actions) can build them.

extension CoachState.PlannedSession {
    public static func new(ref: SessionRef, snapshot: SessionSnapshot) -> Self {
        Self(ref: ref, snapshot: snapshot)
    }
}

extension CoachState.AuthoredWeek {
    public static func new(weekStart: String, sessions: [CoachState.PlannedSession], setAtMs: Int64, why: String? = nil) -> Self {
        Self(weekStart: weekStart, sessions: sessions, setAtMs: setAtMs, why: why)
    }
}

extension CoachState.MoveRecord {
    public static func new(from: SessionRef, to: SessionRef, atMs: Int64) -> Self {
        Self(from: from, to: to, atMs: atMs)
    }
}

extension CoachState.BlockPhase {
    public static func new(weeks: Int64, name: String, focus: String) -> Self {
        Self(weeks: weeks, name: name, focus: focus)
    }
}

extension CoachState.Retest {
    public static func new(id: String, day: String, title: String, measure: CoachState.RetestMeasure) -> Self {
        Self(id: id, day: day, title: title, measure: measure)
    }
}

extension CoachState.TrainingBlock {
    public static func new(
        start: String, weeks: Int64, goal: String, phases: [CoachState.BlockPhase], retests: [CoachState.Retest],
        setAtMs: Int64
    ) -> Self {
        Self(start: start, weeks: weeks, goal: goal, phases: phases, retests: retests, setAtMs: setAtMs)
    }
}

extension CoachState.RetestResult {
    public static func new(
        retest: String, title: String, measure: CoachState.RetestMeasure, day: String, value: Double, atMs: Int64
    ) -> Self {
        Self(retest: retest, title: title, measure: measure, day: day, value: value, atMs: atMs)
    }
}

extension CoachState {
    /// The authored weeks, moves, block, re-test results and the ledger entries of `refs`, as stored: what a plan
    /// change touched, for telling whether it moved since.
    public func planPrint(weeks starts: Set<String>, refs: Set<String>) -> String {
        var s = CoachState()
        s.weeks = weeks.filter { starts.contains($0.weekStart) }
        s.moves = moves
        s.block = block
        s.retestResults = retestResults
        s.ledger = ledger.filter { refs.contains($0.ref.description) }
        let o = s.json
        let parts = ["weeks", "moves", "block", "retestResults", "ledger"].map { k in
            o[k].map { String(decoding: JSON.encode($0), as: UTF8.self) } ?? "-"
        }
        return parts.joined(separator: "|")
    }
}

// MARK: The coach's book

extension CoachState.MemoryNote {
    public static func new(id: String, note: String, topic: CoachState.MemoryTopic, atMs: Int64) -> Self {
        Self(id: id, note: note, topic: topic, atMs: atMs)
    }
}

extension CoachState.CommendationRecord {
    public static func new(week: String, title: String, atMs: Int64) -> Self { Self(week: week, title: title, atMs: atMs) }
}

extension CoachState.VerdictRecord {
    public static func new(week: String, grade: Grade, atMs: Int64) -> Self { Self(week: week, grade: grade, atMs: atMs) }
}

extension CoachState.Commitment {
    public static func new(id: String, what: String, madeMs: Int64, by: String, measure: CoachState.CommitMeasure, target: Int64) -> Self {
        Self(id: id, what: what, madeMs: madeMs, by: by, measure: measure, target: target, status: .open)
    }
}

extension CoachState.PendingCheckIn {
    public static func new(atMs: Int64, topic: CoachState.CheckInTopic, text: String) -> Self { Self(atMs: atMs, topic: topic, text: text) }
}

extension CoachState.PurchaseRecord {
    public static func new(id: String, suggestion: CoachState.SuggestPurchase, atMs: Int64) -> Self {
        Self(id: id, suggestion: suggestion, atMs: atMs, status: .open)
    }
}

extension CoachState.SuggestPurchase {
    public static func new(
        item: String, why: String, basis: String, costLow: Int64, costHigh: Int64, currency: String, url: String?, price: Double?
    ) -> Self {
        Self(item: item, why: why, basis: basis, costLow: costLow, costHigh: costHigh, currency: currency, url: url, price: price)
    }
}

extension CoachState.IntakeQuestion {
    /// One the coach asks, as the setup pages read it back; nil when they could not show it.
    public static func asked(_ v: JSONValue) -> Self? { read(v, coachAdded: true) }
    public var stored: JSONObject { json }
}
