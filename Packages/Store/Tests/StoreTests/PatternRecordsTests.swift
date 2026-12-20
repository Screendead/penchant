import Foundation
import Testing

@testable import Store

@Suite struct PatternRecordsTests {
    @Test func aMarkerRoundTripsWithAndWithoutAHabit() throws {
        let day = try #require(DayKey(year: 2026, month: 7, day: 20))
        let plain = DateMarker(id: "m1", day: day, name: "New job")
        #expect(DateMarker(id: "m1", content: plain.content) == plain)
        #expect(plain.content["habit"] == nil)
        let about = DateMarker(id: "m2", day: day, name: "Moved", habitID: "wine")
        #expect(DateMarker(id: "m2", content: about.content) == about)
        #expect(DateMarker(id: "m3", content: JSONObject(["v": .int(1), "day": .string("July"), "name": .string("x")])) == nil)
    }

    @Test func aWeeksCallsRoundTripAndAGuessReplacesItsHabits() throws {
        let monday = try #require(DayKey(year: 2026, month: 12, day: 14))
        var week = WeekCalls(week: monday, guesses: [CallGuess(habitID: "wine", low: 8, high: 10, madeOn: monday)])
        week = week.setting(CallGuess(habitID: "coffee", low: 14, high: 18, madeOn: monday.adding(days: 3)))
        week = week.setting(CallGuess(habitID: "wine", low: 9, high: 12, madeOn: monday.adding(days: 1)))
        #expect(week.guesses.map(\.habitID) == ["coffee", "wine"])
        #expect(WeekCalls(content: week.content) == week)
        #expect(WeekCalls.id(ownerID: "uid-1", week: monday) == "uid-1_2026-12-14")
    }

    @Test func aRangeTheWrongWayRoundIsNotRead() {
        let bad = JSONObject([
            "v": .int(1), "week": .string("2026-12-14"),
            "guesses": .array([.object(JSONObject(["habit": .string("wine"), "low": .int(9), "high": .int(4), "madeOn": .string("2026-12-14")]))]),
        ])
        #expect(WeekCalls(content: bad)?.guesses.isEmpty == true)
    }
}
