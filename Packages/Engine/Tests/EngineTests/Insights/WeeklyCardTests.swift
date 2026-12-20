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
