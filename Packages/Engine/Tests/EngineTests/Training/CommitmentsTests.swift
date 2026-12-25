import Foundation
import Store
import Testing

@testable import Engine

// No Dart-made vector pins commitments. These are the frozen app's `commitments` group
// (test/train_coach_gaps_test.dart on master) without its standing points, and cases written from reading
// `lib/train/coach/outside.dart`. Day 0 is Monday 2026-01-05 in London.

private func d(_ n: Int) -> DayKey { DayKey(parsing: "2026-01-05")!.adding(days: n) }
private func ms(_ day: Int, hour: Int = 0) -> Int64 {
    Int64(london.start(of: d(day)).timeIntervalSince1970 * 1000) + Int64(hour) * 3_600_000
}
private func at(_ day: Int, hour: Int = 12) -> Date { Date(timeIntervalSince1970: Double(ms(day, hour: hour)) / 1000) }

private func state(commitments: [JSONValue], workouts: [JSONValue] = []) -> CoachState {
    CoachState.read(.object(JSONObject(["commitments": .array(commitments), "workouts": .array(workouts)])))
}

private func commitment(
    _ measure: String = "sessions", target: Int64 = 3, by: Int = 6, status: String = "open"
) -> JSONValue {
    .object(
        JSONObject([
            "id": .string("k1"), "what": .string("Three sessions by Sunday"), "made": .int(ms(0)),
            "by": .string(d(by).text), "measure": .string(measure), "target": .int(target), "status": .string(status),
        ]))
}

private func workout(_ id: String, day: Int, hour: Int = 7, minutes: Int64 = 45, km: Double? = nil, credit: String? = nil)
    -> JSONValue
{
    var o = JSONObject([
        "id": .string(id), "start": .int(ms(day, hour: hour)), "minutes": .int(minutes), "activity": .string("run"),
    ])
    if let km { o["km"] = .double(km) }
    if let credit {
        o["credit"] = .string(credit)
        o["creditRef"] = .string("\(d(day).text)/1")
    }
    return .object(o)
}

private func done(_ day: Int, _ outcome: SessionOutcome = .done, minutes: Int = 0, loggedAtMs: Int64? = nil) -> LogFact {
    LogFact(day: d(day), key: "k", outcome: outcome, minutes: minutes, loggedAtMs: loggedAtMs)
}

@Test func aBrokenCommitmentIsSettledForGoodOnItsDeadline() throws {
    let s = state(commitments: [commitment()])
    let logs = [done(1)]
    #expect(settleCommitments(s, logs, now: at(5), days: london) == nil, "open until its day has passed")
    let settled = try #require(settleCommitments(s, logs, now: at(7), days: london))
    #expect(settled.single.status == .broken && settled.single.settledOn == d(6).text && settled.single.have == 1)

    var after = s
    after.commitments = settled
    #expect(
        settleCommitments(after, logs + [done(2), done(3)], now: at(8), days: london) == nil,
        "a log added later does not reopen it")
}

@Test func aCommitmentIsKeptOnTheDayItIsMet() throws {
    let s = state(commitments: [commitment()])
    let settled = try #require(settleCommitments(s, [done(0), done(1), done(2)], now: at(3), days: london))
    #expect(settled.single.status == .kept && settled.single.settledOn == d(3).text && settled.single.have == 3)
    #expect(settleCommitments(s, [done(0), done(1), done(2, .skipped)], now: at(3), days: london) == nil)
}

@Test func minutesCountOutsideWorkoutsAndHalfAPartialLog() {
    let s = state(commitments: [commitment("minutes", target: 120)], workouts: [workout("w1", day: 3, minutes: 40)])
    let c = s.commitments.single
    let logs = [done(1, minutes: 30), done(2, .partial, minutes: 30)]
    #expect(commitmentProgress(c, logs, unloggedWorkouts(s, logs), days: london) == 85)
}

/// A workout ending within three hours before a trained log is that session; a credited one counts as its log.
@Test func aWorkoutThatIsASessionIsNotOutsideThePlan() {
    let s = state(
        commitments: [commitment("workouts", target: 3)],
        workouts: [workout("w1", day: 1), workout("w2", day: 2), workout("w3", day: 3, credit: "counts")])
    let logged = [done(1, loggedAtMs: ms(1, hour: 10))]
    #expect(outsideWorkouts(s, logged).map(\.id) == ["w2"])
    let c = s.commitments.single
    #expect(commitmentProgress(c, logged, unloggedWorkouts(s, logged), days: london) == 2)
    #expect(settleCommitments(s, logged, now: at(4), days: london)?.single.status == .kept, "w3 is its own log")
}

@Test func kilometresAreWholeAndARunCreditedAsASessionIsStillRun() {
    let s = state(
        commitments: [commitment("km", target: 10)],
        workouts: [workout("w1", day: 1, km: 4.6), workout("w2", day: 2, km: 5.3, credit: "counts"), workout("w3", day: 7, km: 9)])
    let c = s.commitments.single
    #expect(commitmentProgress(c, [done(1, minutes: 60)], unloggedWorkouts(s, []), days: london) == 9)
}

extension Array {
    fileprivate var single: Element { self[0] }
}
