import Foundation
import Store
import Testing

@testable import Engine

private func profile(startWeek: Int64, setAt: Date, cardio: String = "running") throws -> TrainingProfile {
    try #require(
        TrainingProfile.read(
            JSONObject([
                "startedOn": .string("2026-01-05"), "birthYear": .int(1990), "startWeek": .int(startWeek),
                "screenedAt": .int(Int64(setAt.timeIntervalSince1970 * 1000)), "cardio": .string(cardio),
            ]), zone: london.timeZone))
}

/// Day one reads as week 1 of what is left from the level, never the programme's own week number.
@Test func dayOneIsWeekOneFromTheLevel() throws {
    let now = try localTime("2026-01-05T09:00")
    let h = try #require(
        planHeadline(profile: try profile(startWeek: 5, setAt: now), state: CoachState(), logs: [], now: now, days: london))
    #expect(h.title == "Week 1 of 12")
    #expect(h.enteredAt == 5)
    #expect(h.programmeWeek == 5)
}

/// A day of a coach-written week serves the coach's sessions under their refs, and a day the coach left empty
/// serves none, while the table still decides the week.
@Test func anAuthoredWeekReplacesTheTablesDays() throws {
    let now = try localTime("2026-01-05T09:00")
    let p = try profile(startWeek: 5, setAt: now)
    let snapshot = try #require(snapshotOf(weekSessions(5, equipment: [], cardio: .running)[0]))
    let state = CoachState.read(
        .object(
            JSONObject([
                "runsPlan": .bool(true),
                "weeks": .array([
                    .object(
                        JSONObject([
                            "weekStart": .string("2026-01-05"), "setAt": .int(Int64(now.timeIntervalSince1970 * 1000)),
                            "sessions": .array([
                                .object(JSONObject(["ref": .string("2026-01-06/1"), "snapshot": .object(snapshot.json)]))
                            ]),
                        ]))
                ]),
            ])))
    #expect(state.weeks.count == 1)
    let served = upcoming(profile: p, logs: [], now: now, count: 7, days: london, authored: state.weeks, coachRuns: true)
    #expect(served.map(\.ref) == ["2026-01-06/1"])
    #expect(served.first?.plan.key == snapshot.key)
    #expect(served.first?.plan.groups.count == snapshot.spec.groups.count)
}
