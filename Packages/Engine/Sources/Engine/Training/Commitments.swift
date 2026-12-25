import Foundation
import Store

// Training outside the plan and the person's commitments, as closing settles them. Port of the frozen app's
// `lib/train/coach/outside.dart` (`plannedWorkout`, `outsideWorkouts`, `commitmentProgress`, `commitmentStatus`,
// `settleCommitments`).

/// A trained log written from 15 minutes before a workout's start to three hours after its end is that session.
public func plannedWorkout(_ w: CoachState.WorkoutRecord, _ logs: [LogFact]) -> Bool {
    let end = w.startMs + w.minutes * 60_000
    return logs.contains { l in
        guard l.trained, let at = l.loggedAtMs else { return false }
        return at >= w.startMs - 15 * 60_000 && at <= end + 3 * 3_600_000
    }
}

/// The workouts that are not a logged session, one credited as a session among them.
public func unloggedWorkouts(_ state: CoachState, _ logs: [LogFact]) -> [CoachState.WorkoutRecord] {
    state.workouts.filter { !plannedWorkout($0, logs) }
}

/// The workouts that are training outside the plan: not a logged session and not credited as one.
public func outsideWorkouts(_ state: CoachState, _ logs: [LogFact]) -> [CoachState.WorkoutRecord] {
    unloggedWorkouts(state, logs).filter { $0.credit != .counts }
}

/// Workouts are kept from the day the coach's record began, at most 60 days back.
public func workoutsSince(_ state: CoachState, now: Date, days: DayModel) -> Date {
    let today = days.day(containing: now)
    let began = state.takenOverAtMs.map { days.day(containing: instant($0)) } ?? state.ledger.first.flatMap { DayKey(parsing: $0.ref.day) } ?? today
    return days.start(of: max(began, today.adding(days: -60)))
}

/// What `c` has reached, from the day it was made to its deadline: logged sessions (done or partial), those plus
/// outside workouts, their minutes (half a partial log's), or whole kilometres. `workouts` are the `unloggedWorkouts`: one
/// credited as a session counts as that session's log, and its distance is still run. (The frozen app dropped the distance.)
public func commitmentProgress(
    _ c: CoachState.Commitment, _ logs: [LogFact], _ workouts: [CoachState.WorkoutRecord], days: DayModel
) -> Int64 {
    let from = days.day(containing: instant(c.madeMs))
    guard let by = DayKey(parsing: c.by) else { return 0 }
    func inside(_ day: DayKey) -> Bool { day >= from && day <= by }
    let trained = logs.filter { $0.trained && inside($0.day) }
    let all = workouts.filter { inside(days.day(containing: instant($0.startMs))) }
    let extra = all.filter { $0.credit != .counts }
    switch c.measure {
    case .sessions: return Int64(trained.count)
    case .workouts: return Int64(trained.count + extra.count)
    case .minutes:
        let logged = trained.reduce(0) { $0 + ($1.outcome == .done ? $1.minutes : $1.minutes / 2) }
        return Int64(logged) + extra.reduce(0) { $0 + $1.minutes }
    case .km: return Int64(all.reduce(0.0) { $0 + ($1.km ?? 0) }.rounded(.down))
    }
}

/// `c` as it stands at `now`: a settled one as stored; an open one kept once its target is met, broken once its
/// deadline's day has passed short of it.
public func commitmentStatus(
    _ c: CoachState.Commitment, _ logs: [LogFact], _ workouts: [CoachState.WorkoutRecord], now: Date, days: DayModel
) -> (status: CoachState.CommitStatus, have: Int64, on: String?) {
    if c.status != .open { return (c.status, c.have ?? 0, c.settledOn ?? c.by) }
    let today = days.day(containing: now)
    let have = commitmentProgress(c, logs, workouts, days: days)
    let by = DayKey(parsing: c.by)
    let past = by.map { today > $0 } ?? false
    if have >= c.target { return (.kept, have, past ? c.by : today.text) }
    if past { return (.broken, have, c.by) }
    return (.open, have, nil)
}

/// `state`'s commitments with every open one that is met, or whose deadline has passed, settled for good; nil when
/// none settles. `logs` are the person's logs without credited workouts, which this adds.
public func settleCommitments(_ state: CoachState, _ logs: [LogFact], now: Date, days: DayModel)
    -> [CoachState.Commitment]?
{
    let workouts = unloggedWorkouts(state, logs)
    let all = logs + creditFacts(state, days: days)
    var changed = false
    let out = state.commitments.map { c -> CoachState.Commitment in
        guard c.status == .open else { return c }
        let s = commitmentStatus(c, all, workouts, now: now, days: days)
        guard s.status != .open else { return c }
        changed = true
        var settled = c
        settled.status = s.status
        settled.have = s.have
        settled.settledOn = s.on ?? c.by
        return settled
    }
    return changed ? out : nil
}

private func instant(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
