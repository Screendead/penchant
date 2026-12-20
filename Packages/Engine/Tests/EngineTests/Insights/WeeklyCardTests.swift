import Foundation
import Testing
import Engine
import Store

@Test func aWeekIsReadyFromSunday1700AndWaitsHoweverLateTheOpen() {
    let sunday = DayKey(year: 2026, month: 12, day: 13)!
    let monday = sunday.adding(days: -6)
    #expect(WeekWindow.latestReady(at: insightsWhen(sunday, 16, 59), days: insightsZone) == monday.adding(days: -7))
    #expect(WeekWindow.latestReady(at: insightsWhen(sunday, 18), days: insightsZone) == monday)
    #expect(WeekWindow.latestReady(at: insightsWhen(sunday.adding(days: 4), 9), days: insightsZone) == monday)

    let first = WeekWindow.open(at: insightsWhen(sunday, 18), days: insightsZone, lastBuilt: monday.adding(days: -7))
    #expect(first.build == monday && first.skipped.isEmpty)
    let again = WeekWindow.open(at: insightsWhen(sunday.adding(days: 4), 9), days: insightsZone, lastBuilt: monday)
    #expect(again.build == nil)
    let late = WeekWindow.open(at: insightsWhen(sunday.adding(days: 10), 9), days: insightsZone, lastBuilt: monday.adding(days: -14))
    #expect(late.build == monday.adding(days: 7) && late.skipped == [monday.adding(days: -7), monday])
}

@Test func aClockMovedAcrossAZoneNeverBuildsAWeekTwice() {
    let sunday = DayKey(year: 2026, month: 12, day: 13)!
    let monday = sunday.adding(days: -6)
    let instant = insightsWhen(sunday, 18)
    let auckland = DayModel(timeZone: TimeZone(identifier: "Pacific/Auckland")!)
    let there = WeekWindow.open(at: instant, days: auckland, lastBuilt: monday)
    #expect(there.build == nil)
    let honolulu = DayModel(timeZone: TimeZone(identifier: "Pacific/Honolulu")!)
    #expect(WeekWindow.open(at: instant, days: honolulu, lastBuilt: monday).build == nil)
}

@Test func theCardLeadsWithTheBusiestHabitAndItsTwoNumbers() {
    let monday = DayKey(year: 2026, month: 12, day: 7)!
    let urges = [
        UrgeMoment(habitID: "wine", at: insightsWhen(monday, 19), strength: 3, outcome: .passed),
        UrgeMoment(habitID: "wine", at: insightsWhen(monday.adding(days: 2), 19), strength: 4, outcome: .hadOne),
        UrgeMoment(habitID: "wine", at: insightsWhen(monday.adding(days: 9), 19), strength: 4, outcome: .passed),
    ]
    let card = WeeklyCard(week: monday, journal: insightsJournal(), urges: urges)
    #expect(card.headline?.habitID == "wine" && card.headline?.total == 9 && card.headline?.usual == 9)
    #expect(card.headline?.comparison.line == "1.3 a day. Usually 1.3.")
    #expect(card.headline?.urges?.line == "2 urges this week, 1 passed")
    #expect(card.others.isEmpty && card.patterns.isEmpty)
}

@Test func aRelaunchNeverRaisesAnOpenedCardAndLateOpensKeepTheirSkippedWeeks() throws {
    let sunday = DayKey(year: 2026, month: 12, day: 13)!
    let monday = sunday.adding(days: -6)
    var state = WeekState()
    let built = state.open(at: insightsWhen(sunday, 18), days: insightsZone)
    #expect(built)
    state.opened.insert(monday)
    let kept = try JSONDecoder().decode(WeekState.self, from: JSONEncoder().encode(state))
    #expect(kept == state && kept.waiting == nil)

    var late = kept
    let again = late.open(at: insightsWhen(sunday.adding(days: 4), 9), days: insightsZone)
    #expect(!again)
    late.open(at: insightsWhen(sunday.adding(days: 21), 18), days: insightsZone)
    late.open(at: insightsWhen(sunday.adding(days: 42), 18), days: insightsZone)
    let weeks = (1...6).map { monday.adding(days: 7 * $0) }
    #expect(late.lastBuilt == weeks[5] && late.waiting == weeks[5])
    #expect(late.skipped == [weeks[0], weeks[1], weeks[3], weeks[4]])
}

@Test func triggersSplitByHabitAndTheBarsAreSevenWeeksEndingWithThisOne() {
    let monday = DayKey(year: 2026, month: 12, day: 7)!
    var uses: [HabitUse] = []
    for n in 0..<49 {
        let day = monday.adding(days: n - 42)
        uses.append(HabitUse(habitID: "wine", at: insightsWhen(day, 20), measure: n < 42 ? 1 : 2, triggers: ["feeling/stressed"]))
        if n % 7 == 0 { uses.append(HabitUse(habitID: "coffee", at: insightsWhen(day, 8), measure: 1, triggers: ["place/work"])) }
    }
    let created = insightsWhen(monday.adding(days: -60), 9)
    let habits = ["wine", "coffee"].map { HabitInfo(id: $0, createdAt: created, archived: false) }
    let card = WeeklyCard(
        week: monday, journal: JournalDays(dayModel: insightsZone, habits: habits, uses: uses),
        moodWords: ["calm", "tired", "calm"])
    #expect(card.weeks == [7, 7, 7, 7, 7, 7, 14])
    #expect(card.headline?.triggers.map(\.entries) == [7] && card.others.first?.triggers.map(\.entries) == [1])
    #expect(card.headline?.triggers.first?.label != card.others.first?.triggers.first?.label)
    #expect(card.moods.map(\.word) == ["calm", "tired"] && card.moods.first?.logs == 2)
}
