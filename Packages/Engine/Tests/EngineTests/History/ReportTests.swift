import Foundation
import Testing
@testable import Engine
import Store

// A report's period rolls back from today in whole weeks: "1 month" once read 1 to 17 December and showed 1 dram,
// not 9. Its figures are the ones Trends draws, from the same book, counting evenings.

@Test func everyPeriodRollsBackFromTodayInWholeWeeks() {
    let today = DayKey(year: 2026, month: 12, day: 17)!
    #expect(ReportOptions.Period.fourWeeks.start(today: today) == DayKey(year: 2026, month: 11, day: 20)!)
    for period in ReportOptions.Period.allCases {
        #expect(period.days % 7 == 0)
        #expect(period.start(today: today).days(to: today) + 1 == period.days)
    }
    #expect(ReportOptions.Paper(region: "US") == .letter && ReportOptions.Paper(region: "GB") == .a4)
}

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)
private let today = DayKey(year: 2026, month: 12, day: 17)!

private func at(_ day: DayKey, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

private let created = at(today.adding(days: -400), 12)
private let whisky = FigureHabit(
    info: HabitInfo(id: "whisky", createdAt: created, archived: false), name: "Whisky", category: "alcohol",
    unitLabel: "drams", unitSingular: "dram", baseUnit: "drink",
    strength: FigureStrength(unit: .ukUnit, servingMl: 25, abv: 40))
private let vape = FigureHabit(
    info: HabitInfo(id: "vape", createdAt: created, archived: false), name: "Vape", category: "nicotine",
    unitLabel: "vapes", unitSingular: "vape", baseUnit: "puff")

private func book(_ uses: [HabitUse]) -> FigureBook {
    FigureBook(
        days: JournalDays(dayModel: model, habits: [whisky.info, vape.info], uses: uses, counting: .evening),
        habits: [whisky, vape], today: today)
}

@Test func garethsFourWeeksHoldTheWholeRollingSpanNotTheMonthSoFar() {
    // Eight drams in November's last fortnight and one this month.
    var uses = (0..<8).map { HabitUse(habitID: "whisky", at: at(DayKey(year: 2026, month: 11, day: 21 + $0)!, 21), measure: 1) }
    uses.append(HabitUse(habitID: "whisky", at: at(DayKey(year: 2026, month: 12, day: 6)!, 21), measure: 1))
    // The day before the period is out.
    uses.append(HabitUse(habitID: "whisky", at: at(DayKey(year: 2026, month: 11, day: 19)!, 21), measure: 5))
    let data = ReportData.make(ReportOptions(habitIDs: ["whisky"]), book: book(uses))
    let habit = try! #require(data.habits.first)
    #expect(habit.total == "9 drams")
    #expect(data.period == "20 November to 17 December 2026")
    #expect(habit.days.count == 28 && habit.days.first?.day == DayKey(year: 2026, month: 11, day: 20)!)
    #expect(habit.weeks.count == 4 && habit.weeks.map(\.count).reduce(0, +) == 9)
    // 25 ml at 40% is a unit; nine units over four weeks.
    #expect(habit.topLine == "2.3 units a week over the last 4 weeks")
    #expect(habit.totalUnits == "9 units" && habit.weeks.allSatisfy { $0.units == $0.count })
    #expect(habit.days.first?.text == "none")
    #expect(habit.months.map(\.name) == ["November 2026", "December 2026"])
    #expect(habit.months.allSatisfy { $0.cells.count % 7 == 0 })
}

@Test func theReportsFiguresAreTheBooks() {
    let uses = (0..<60).map { HabitUse(habitID: "vape", at: at(today.adding(days: -$0), 8 + $0 % 12), measure: Double($0 % 4)) }
    let b = book(uses)
    for period in ReportOptions.Period.allCases {
        let habit = ReportData.make(ReportOptions(habitIDs: ["vape"], period: period), book: b).habits[0]
        guard case .amount(let total) = b.value(.rangeTotal, .init(.habit, id: "vape"), rangeDays: period.days, at: .now),
            case .hours(let hours) = b.value(.hourProfile, .init(.habit, id: "vape"), rangeDays: period.days, at: .now)
        else { Issue.record("no figure"); return }
        #expect(habit.days.map(\.count).reduce(0, +) == total)
        #expect(habit.weeks.map(\.count).reduce(0, +) == total)
        #expect(habit.hours == hours.hours)
        #expect(habit.weeks.allSatisfy { $0.units == nil } && habit.totalUnits == nil && habit.unitsHead == nil)
        #expect(habit.topLine.hasSuffix(" a day over the " + period.name.lowercased()))
        #expect(habit.hoursTitle == (period.days > 90 ? "Time of day, last 90 days" : "Time of day"))
    }
}

@Test func aDramAfterMidnightCountsToTheEveningBefore() {
    let friday = today.adding(days: -1)
    let data = ReportData.make(
        ReportOptions(habitIDs: ["whisky"]), book: book([HabitUse(habitID: "whisky", at: at(today, 1), measure: 1)]))
    let days = data.habits[0].days
    #expect(days.first { $0.day == friday }?.count == 1 && days.last?.count == 0)
    #expect(data.habits[0].hours[1] == 1)
}

@Test func theLineIsReadAgainstTheDaysAndNotesFollowTheSwitch() {
    let uses = [4.0, 1, 5].enumerated().map { HabitUse(habitID: "vape", at: at(today.adding(days: -$0.offset), 12), measure: $0.element) }
    let note = JournalItem(id: "n", kind: .entryNote, recordID: "n", day: today, at: at(today, 12), text: "after work", habitID: "vape")
    let old = JournalItem(id: "o", kind: .entryNote, recordID: "o", day: today.adding(days: -40), at: at(today.adding(days: -40), 12), text: "old", habitID: "vape")
    let lines = ["vape": HabitLine(amount: 3, period: .day)]
    var options = ReportOptions(habitIDs: ["vape"])
    let off = ReportData.make(options, book: book(uses), lines: lines, notes: [note, old])
    #expect(off.habits[0].line == "3 vapes a day, over it on 2 of 28 days")
    #expect(off.habits[0].notes.isEmpty && !off.notesIncluded)
    options.notes = true
    let on = ReportData.make(options, book: book(uses), lines: lines, notes: [note, old], locked: 2)
    #expect(on.habits[0].notes.map(\.text) == ["after work"] && on.habits[0].notes[0].when == "Thu 17 Dec, 12:00")
    #expect(on.lockedLine == "Left out: 2 entries that would not open on this phone.")
}

@Test func entriesTheUnitsCannotCountAreNamedNotHidden() {
    let gin = FigureHabit(
        info: HabitInfo(id: "gin", createdAt: created, archived: false), name: "Gin", category: "alcohol",
        unitLabel: "glasses", unitSingular: "glass", strength: FigureStrength(unit: .ukUnit, servingMl: 50))
    let uses = [
        HabitUse(habitID: "gin", at: at(today, 20), measure: 1, abv: 40),
        HabitUse(habitID: "gin", at: at(today.adding(days: -1), 20), measure: 1),
        HabitUse(habitID: "gin", at: at(today.adding(days: -2), 20), measure: 1),
    ]
    let b = FigureBook(
        days: JournalDays(dayModel: model, habits: [gin.info], uses: uses, counting: .evening), habits: [gin], today: today)
    let habit = ReportData.make(ReportOptions(habitIDs: ["gin"], period: .twelveMonths), book: b).habits[0]
    #expect(habit.total == "3 glasses" && habit.totalUnits == "2 units")
    #expect(habit.unitsLeftOut == "2 entries have no strength, so they are not in the units")
    #expect(habit.peak == "1 glass, Tue 15 Dec 2026")
}

// The older app's `dayScores` and tag counts, which the printed page shades and lists.
@Test func aDayIsShadedByItsDistanceFromTheAverageDayWithAny() {
    #expect(ReportData.scores([1, 2, 3, 4, 0]) == [0, 0, 0, 0, nil])
    let scores = ReportData.scores([1, 2, 3, 4, 5, 0])
    #expect(scores[2] == 0 && scores[5] == nil && abs(scores[4]! - 2 / 2.5.squareRoot()) < 1e-12)
}

@Test func thePersonsOwnWordsStayOutOfTheTagsWithTheNotes() {
    let at = Date(timeIntervalSince1970: 0)
    let uses = [["social/friends", "leaving do"], ["social/friends"], ["leaving do"], []].map { HabitUse(habitID: "wine", at: at, measure: 1, triggers: $0) }
    let without = ReportData.tags(uses, ownWords: false), with = ReportData.tags(uses, ownWords: true)
    #expect(without.0.map(\.entries) == [2] && without.tagged == 2)
    #expect(with.0.count == 2 && with.tagged == 3)
}
