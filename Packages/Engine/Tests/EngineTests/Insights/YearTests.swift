import Foundation
import Testing
import Engine
import Store

// The frozen app's year tests (`test/year_data_test.dart` on master), case for case.

private func day(_ y: Int, _ m: Int, _ d: Int) -> DayKey { DayKey(year: y, month: m, day: d)! }

private func daily(_ habit: String, from: DayKey, _ days: Int, _ q: Double) -> [HabitUse] {
    (0..<days).map { HabitUse(habitID: habit, at: insightsWhen(from.adding(days: $0), 9), measure: q) }
}

private func journal(_ uses: [HabitUse], habits: [String] = ["coffee"]) -> JournalDays {
    let created = insightsWhen(day(2020, 1, 1), 9)
    return JournalDays(
        dayModel: insightsZone, habits: habits.map { HabitInfo(id: $0, createdAt: created, archived: false) }, uses: uses)
}

private func log(_ id: String, _ planned: DayKey, outcome: SessionOutcome = .done, key: String = "n-w01-easy") -> SessionLog {
    SessionLog(id: id, sessionKey: key, plannedFor: planned.text, outcome: outcome)
}

private func weigh(_ at: Date, _ kg: Double) -> WeighIn {
    WeighIn.read(JSONObject(["at": .int(Int64(at.timeIntervalSince1970 * 1000)), "kg": .double(kg)]))!
}

@Test func theYearIsInSeasonFromDecemberToMidJanuary() {
    #expect(Year.inSeason(day(2026, 11, 30)) == nil)
    #expect(Year.inSeason(day(2026, 12, 1)) == 2026)
    #expect(Year.inSeason(day(2026, 12, 31)) == 2026)
    #expect(Year.inSeason(day(2027, 1, 15)) == 2026)
    #expect(Year.inSeason(day(2027, 1, 16)) == nil)
}

@Test func onlyTheYearsEntriesOfHabitsThatStillExistCountEachOnItsOwnDayAcrossTheClockChange() throws {
    let uses =
        daily("coffee", from: day(2026, 3, 27), 6, 1) + [
            HabitUse(habitID: "coffee", at: insightsWhen(day(2025, 12, 31), 23, 30), measure: 5),
            HabitUse(habitID: "gone", at: insightsWhen(day(2026, 6, 1), 9), measure: 5),
            // Tomorrow, from a device clock ahead of this one.
            HabitUse(habitID: "coffee", at: insightsWhen(day(2026, 12, 15), 9), measure: 5),
            // 23:30 by the clock: the day lost an hour at 01:00.
            HabitUse(habitID: "coffee", at: insightsWhen(day(2026, 3, 29), 22, 30), measure: 0.5),
        ]
    let s = try #require(Year.summary(2026, journal: journal(uses), today: day(2026, 12, 14)))
    let coffee = try #require(s.habits.first)
    #expect(s.habits.count == 1)
    // Six days, 29 March holding two entries: the cover counts days, which no habit's own line can outnumber.
    #expect(s.daysLogged == 6)
    #expect(s.start == day(2026, 3, 27))
    #expect(s.end == day(2026, 12, 15))
    #expect(s.beganLate)
    #expect(s.running)
    // 29 March is day 87 of 2026 and the night the clocks go forward; the half lands on it, not the day after.
    #expect(coffee.daily[87] == 1.5)
    #expect(coffee.daily[88] == 1)
    #expect(coffee.total == 6.5)
    #expect(coffee.daysLogged == 6)
}

@Test func busiestAndQuietestCompareMonthsByTheirDaysInTheSpanAndAShortMonthNeverStandsForOne() throws {
    let uses =
        // Began 20 October: 12 days at 3 a day reads busier than November's 30 at 2, though November's total is larger.
        daily("coffee", from: day(2026, 10, 20), 12, 3) + daily("coffee", from: day(2026, 11, 1), 30, 2)
        // December's 3 days at 9 a day are too few to count.
        + daily("coffee", from: day(2026, 12, 1), 3, 9)
    let s = try #require(Year.summary(2026, journal: journal(uses), today: day(2026, 12, 3)))
    let coffee = try #require(s.habits.first)
    #expect(coffee.busiest == YearMonth(month: 10, perDay: 3))
    #expect(coffee.quietest == YearMonth(month: 11, perDay: 2))
    #expect(s.clearDays == 0)
}

@Test func aHabitWithTooFewDaysGetsNoCardAndOneMonthAloneHasNoBusiestOrQuietest() throws {
    let uses = daily("coffee", from: day(2026, 12, 1), 20, 1) + daily("tea", from: day(2026, 12, 1), Year.habitFloorDays - 1, 1)
    let s = try #require(Year.summary(2026, journal: journal(uses, habits: ["coffee", "tea"]), today: day(2026, 12, 31)))
    #expect(s.habits.map(\.id) == ["coffee"])
    #expect(s.habits[0].busiest == nil)
    #expect(s.habits[0].quietest == nil)
    // Days 21 to 31 have no entry; the tea entries sit inside coffee's days.
    #expect(s.clearDays == 11)
    #expect(!s.running)
    #expect(s.cards == [.journal, .habit(s.habits[0])])
}

@Test func aPastYearRunsToItsLastDayAndALeapYearHas366() throws {
    let s = try #require(
        Year.summary(2028, journal: journal(daily("coffee", from: day(2028, 12, 25), 7, 1)), today: day(2029, 1, 10)))
    #expect(s.dayCount == 366)
    #expect(s.end == day(2029, 1, 1))
    #expect(s.habits[0].daily.count == 366)
    #expect(s.habits[0].daily[365] == 1)
}

@Test func aYearWithNoEntryHasNoCards() {
    #expect(Year.summary(2026, journal: journal(daily("coffee", from: day(2025, 6, 1), 30, 1)), today: day(2026, 12, 14)) == nil)
    #expect(Year.summary(2027, journal: journal(daily("coffee", from: day(2026, 6, 1), 30, 1)), today: day(2026, 12, 14)) == nil)
}

@Test func trainingCountsThePlansFinishedSessionsOfTheYearNotSnacksSkipsOrLastYear() throws {
    func logs(_ done: Int) -> [SessionLog] {
        (0..<done).map { log("d\($0)", day(2026, 11, 2 + $0)) } + [
            log("skip", day(2026, 11, 20), outcome: .skipped), log("part", day(2026, 11, 21), outcome: .partial),
            log("snack", day(2026, 11, 22), key: "snack"), log("old", day(2025, 11, 22)),
        ]
    }
    let coffee = journal(daily("coffee", from: day(2026, 11, 1), 10, 1))
    let few = Year.summary(2026, journal: coffee, today: day(2026, 12, 14), sessions: logs(Year.trainingFloorSessions - 1))
    #expect(few?.training == nil)
    let t = try #require(Year.summary(2026, journal: coffee, today: day(2026, 12, 14), sessions: logs(4))?.training)
    #expect(t.sessions == 4)
    #expect(t.first == day(2026, 11, 2))
    #expect(t.days == [305, 306, 307, 308])
    // None was timed, so none counts time, whatever its planned length.
    #expect(t.minutes == 0)
    #expect(t.timed == 0)
}

@Test func timeTrainedIsHowLongSessionsTookNotTheirPlannedLength() throws {
    func timed(_ id: String, _ i: Int, took: Int? = nil, heart: SessionHeart? = nil) -> SessionLog {
        let start = insightsWhen(day(2026, 11, 2 + i), 7).timeIntervalSince1970 * 1000
        return SessionLog(
            id: id, sessionKey: "n-w01-easy", plannedFor: day(2026, 11, 2 + i).text, outcome: .done,
            loggedAtMs: took.map { Int64(start) + Int64($0 * 60_000) }, heart: heart,
            startedAtMs: took == nil ? nil : Int64(start))
    }
    let sessions = [
        timed("a", 0, took: 25), timed("b", 1, took: 52), timed("c", 2, heart: SessionHeart(minutes: 31, avgBpm: 130, maxBpm: 160)),
        timed("d", 3),
    ]
    let coffee = journal(daily("coffee", from: day(2026, 11, 2), 10, 1))
    let t = try #require(Year.summary(2026, journal: coffee, today: day(2026, 12, 14), sessions: sessions)?.training)
    #expect(t.sessions == 4)
    #expect(t.timed == 3)
    #expect(t.minutes == 25 + 52 + 31)
}

@Test func weighInsGiveTheYearsFirstAndLatestByTheirOwnTime() throws {
    let weighIns = [
        weigh(insightsWhen(day(2026, 12, 13), 7), 82.9), weigh(insightsWhen(day(2025, 12, 20), 7), 90),
        weigh(insightsWhen(day(2026, 11, 2), 7), 84.2), weigh(insightsWhen(day(2026, 11, 20), 7), 83.5),
    ]
    let coffee = journal(daily("coffee", from: day(2026, 11, 1), 10, 1))
    let w = try #require(Year.summary(2026, journal: coffee, today: day(2026, 12, 14), weighIns: weighIns)?.weight)
    #expect(w.first.kg == 84.2)
    #expect(w.latest.kg == 82.9)
    #expect(w.days.count == 3)
}
