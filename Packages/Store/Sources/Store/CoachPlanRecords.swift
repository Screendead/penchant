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
