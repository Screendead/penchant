import Foundation
import Store

// What closing days reads of the plan, and where the first close starts. Port of the frozen app's `dayPlanFor`
// and the closing half of `openEdit` (`lib/train/coach/proactive.dart`).

/// Each day's sessions as they stood that day: the coach's week where it wrote one, otherwise the table as served
/// on the morning of that day.
public func dayPlanFor(
    profile: TrainingProfile, logs: [SessionLog], weeks: [CoachState.AuthoredWeek], days: DayModel
) -> (DayKey) -> [PlannedSession] {
    { day in
        if let w = authoredWeek(for: day, in: weeks) {
            return w.sessions.filter { $0.ref.day == day.text }.map { PlannedSession(ref: $0.ref, snapshot: $0.snapshot) }
        }
        // Logs of the day itself would hide its sessions as already done.
        let before = logs.filter { $0.plannedDay < day }
        return upcoming(profile: profile, logs: before, readiness: .unknown, now: days.start(of: day), count: 1, days: days)
            .compactMap { s in
                guard let ref = SessionRef.parse(s.ref.map(JSONValue.string)), let snap = snapshotOf(s.plan) else {
                    return nil
                }
                return PlannedSession(ref: ref, snapshot: snap)
            }
    }
}

/// The days an open closes into `state`'s ledger: from the day after `closedThrough`, or the first time from the
/// day the coach took over. With neither, nothing before today counts: the ledger begins empty, closed through
/// yesterday. Nil when there is nothing to close. Only new entries are returned, in the order they join.
public func closingAtOpen(
    _ state: CoachState, planFor: (DayKey) -> [PlannedSession], miss: MissCost, now: Date, days: DayModel
) -> (added: [LedgerEntry], closedThrough: DayKey)? {
    let through = state.closedThrough.flatMap { DayKey(parsing: $0) }
    let yesterday = days.day(containing: now).adding(days: -1)
    if through == nil && state.takenOverAtMs == nil { return (added: [], closedThrough: yesterday) }
    let createdAt = days.day(containing: state.takenOverAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? now)
    let closed = closeDays(
        ledger: state.ledger, closedThrough: through, miss: miss, planFor: planFor, now: now, createdAt: createdAt,
        days: days)
    guard let next = closed.closedThrough, next != through else { return nil }
    return (added: Array(closed.ledger.dropFirst(state.ledger.count)), closedThrough: next)
}

/// The cost a close stamps on its new entries: the intake answers, later ones in `intakes` over earlier, priced by
/// `missCostFor`. Light is written as full: the two differ only in the standing number, which this build never
/// shows (training.md section 8).
public func closingMissCost(_ intakes: [CoachState.Intake]) -> MissCost {
    var answers: [String: IntakeAnswer] = [:]
    for intake in intakes {
        for (id, a) in intake.answers { answers[id] = IntakeAnswer(choices: a.choices, yes: a.yes, skipped: a.skipped) }
    }
    return missCostFor(answers) == MissCost.none ? .none : .full
}

/// The sessions whose logs hold the snapshot they were served.
public func servedRefs(_ logs: [SessionLog]) -> Set<SessionRef> {
    Set(logs.compactMap { $0.served == nil ? nil : SessionRef.parse($0.ref.map(JSONValue.string)) })
}
