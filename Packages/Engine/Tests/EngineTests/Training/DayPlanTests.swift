import Foundation
import Store
import Testing

@testable import Engine

// No Dart-made vector pins `dayPlanFor` or `openEdit`'s first close directly. The first two tests hold it to the
// vectors that pin what it is built from (17's planned fortnight, 15's first day of `upcoming`); the rest are
// cases written from reading `lib/train/coach/proactive.dart` on master.

private func plannedJSON(_ sessions: [PlannedSession]) -> JSONValue { .array(sessions.map { .object($0.json) }) }

@Test func eachDayServesTheFrozenAppsPlannedFortnight() throws {
    let first = try #require(try TrainingVectors.load("17-training-ledger").first?.object)
    let planned = try #require(first["planned"]?.object)
    let planFor = dayPlanFor(profile: try profile(first["profile"]), logs: [], weeks: [], days: london)
    let start = try #require(DayKey(parsing: "2026-01-05"))
    for i in 0..<14 {
        let day = start.adding(days: i)
        let diff = firstDifference(plannedJSON(planFor(day)), planned[day.text] ?? .array([]))
        #expect(diff == nil, "\(day.text)\(diff ?? "")")
    }
}

@Test func aDaysPlanIsTheFrozenAppsFirstDayOfUpcoming() throws {
    let cases = try TrainingVectors.load("15-training-replay")
    #expect(cases.count == 17)
    for c in cases {
        let o = try #require(c.object)
        let name = o["name"]!.string!
        let now = try localTime(o["now"]!.string!)
        let today = london.day(containing: now)
        let planFor = dayPlanFor(
            profile: try profile(o["profile"]), logs: try o["logs"]!.array!.map(sessionLog), weeks: [], days: london)
        let got = planFor(today).map { "\($0.ref) \($0.snapshot.key)" }
        let want = o["upcoming"]!.array!.compactMap { v -> String? in
            guard let u = v.object, u["at"]!.string!.hasPrefix(today.text) else { return nil }
            return "\(u["ref"]!.string!) \(u["key"]!.string!)"
        }
        #expect(got == want, "\(name)")
    }
}

private func fortnightProfile() throws -> TrainingProfile {
    let first = try TrainingVectors.load("17-training-ledger").first?.object
    return try profile(first?["profile"])
}

@Test func aSessionLoggedOnItsDayStaysInThatDaysPlan() throws {
    let p = try fortnightProfile()
    let monday = try #require(DayKey(parsing: "2026-01-05"))
    let log = SessionLog(id: "l1", sessionKey: "n-w01-mob-1", plannedFor: monday.text, outcome: .done)
    let plan = dayPlanFor(profile: p, logs: [log], weeks: [], days: london)(monday)
    #expect(plan.map { "\($0.ref) \($0.snapshot.key)" } == ["2026-01-05/1 n-w01-mob-1"])
}

@Test func aWeekTheCoachWroteServesItsOwnSessionsAndNoTable() throws {
    let p = try fortnightProfile()
    let table = dayPlanFor(profile: p, logs: [], weeks: [], days: london)
    let snapshot = try #require(table(DayKey(parsing: "2026-01-05")!).first?.snapshot)
    let state = CoachState.read(
        .object(
            JSONObject([
                "weeks": .array([
                    .object(
                        JSONObject([
                            "weekStart": .string("2026-01-12"), "setAt": .int(1_767_000_000_000),
                            "sessions": .array([
                                .object(JSONObject(["ref": .string("2026-01-14/2"), "snapshot": .object(snapshot.json)]))
                            ]),
                        ]))
                ])
            ])))
    #expect(state.weeks.count == 1)
    let planFor = dayPlanFor(profile: p, logs: [], weeks: state.weeks, days: london)
    #expect(planFor(DayKey(parsing: "2026-01-14")!).map(\.ref.description) == ["2026-01-14/2"])
    #expect(planFor(DayKey(parsing: "2026-01-13")!).isEmpty)
    #expect(!planFor(DayKey(parsing: "2026-01-11")!).isEmpty, "the day before the coach's week is the table's")
}

private func coachState(_ fields: JSONObject) -> CoachState { CoachState.read(.object(fields)) }

@Test func theFirstCloseWithNoCoachTakeoverStartsAnEmptyLedgerAtYesterday() throws {
    let p = try fortnightProfile()
    let planFor = dayPlanFor(profile: p, logs: [], weeks: [], days: london)
    let now = try localTime("2026-01-08T09:00")
    let closed = try #require(closingAtOpen(coachState(JSONObject()), planFor: planFor, miss: .full, now: now, days: london))
    #expect(closed.added.isEmpty && closed.closedThrough.text == "2026-01-07")
}

@Test func closingRunsFromTheTakeoverDayToYesterdayOnceADay() throws {
    let p = try fortnightProfile()
    let planFor = dayPlanFor(profile: p, logs: [], weeks: [], days: london)
    let takenOver = Int64(try localTime("2026-01-05T20:00").timeIntervalSince1970 * 1000)
    var state = coachState(JSONObject(["takenOverAt": .int(takenOver)]))
    let now = try localTime("2026-01-08T09:00")
    let closed = try #require(closingAtOpen(state, planFor: planFor, miss: .full, now: now, days: london))
    #expect(closed.closedThrough.text == "2026-01-07")
    #expect(closed.added.map(\.ref.description) == ["2026-01-05/1", "2026-01-06/1", "2026-01-07/1"])
    #expect(closed.added.allSatisfy { $0.miss == .full && $0.snapshot != nil })

    state.ledger = closed.added
    state.closedThrough = closed.closedThrough.text
    let again = closingAtOpen(state, planFor: planFor, miss: .full, now: try localTime("2026-01-08T21:00"), days: london)
    #expect(again == nil)
    let next = try #require(
        closingAtOpen(state, planFor: planFor, miss: .none, now: try localTime("2026-01-09T07:00"), days: london))
    #expect(next.added.map(\.ref.description) == ["2026-01-08/1"] && next.added[0].miss == .none)
}

@Test func lightMissesAreWrittenAsFullAndTheAppsAnswerWins() {
    func intake(_ id: String, _ choice: String) -> CoachState.Intake {
        coachState(
            JSONObject([
                "intake": .object(
                    JSONObject([
                        "answers": .object(
                            JSONObject([id: .object(JSONObject(["at": .int(1_767_000_000_000), "choices": .array([.string(choice)])]))]))
                    ]))
            ])
        ).intake
    }
    #expect(closingMissCost([]) == .full)
    #expect(closingMissCost([intake("style.skip", skipLetGo)]) == MissCost.none)
    #expect(closingMissCost([intake("style.skip", skipLetGo), intake("style.skip", skipOwe)]) == .full)
    #expect(closingMissCost([intake("style.skip", skipOwe), intake("style.skip", skipLetGo)]) == MissCost.none)
}
