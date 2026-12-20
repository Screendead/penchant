import Foundation
import Testing
import Engine
import Store

private let zoneModel = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)
private let seamToday = DayKey(year: 2026, month: 12, day: 20)!

private func when(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
    zoneModel.start(of: day).addingTimeInterval(Double(hour * 3600 + minute * 60))
}

/// Wine most evenings for `days` days to `seamToday`, Fridays and Saturdays twice, tagged Stressed on Fridays.
private func journal(days: Int = 120) -> JournalDays {
    var uses: [HabitUse] = []
    for n in 0..<days {
        let day = seamToday.adding(days: -n)
        let weekend = day.weekdayIndex == 4 || day.weekdayIndex == 5
        uses.append(HabitUse(habitID: "wine", at: when(day, 20), measure: 1, triggers: day.weekdayIndex == 4 ? ["feeling/stressed"] : []))
        if weekend { uses.append(HabitUse(habitID: "wine", at: when(day, 21), measure: 1)) }
    }
    let created = when(seamToday.adding(days: -days), 9)
    return JournalDays(dayModel: zoneModel, habits: [HabitInfo(id: "wine", createdAt: created, archived: false)], uses: uses)
}

@Test func untilTheModelPassesItsGatesTheReportHoldsNoFindingAndNoRefusal() {
    let report = InsightsEngine.report(InsightsInput(today: seamToday, journal: journal()))
    #expect(!LinkModel.passedItsGates)
    #expect(report.patterns.isEmpty && report.notClear.isEmpty && report.unavailable.isEmpty)
    #expect(report.format == InsightsReport.currentFormat && report.asOf == seamToday)
    #expect(report.modelDays == 120)
}

@Test func descriptionsRideTheReportLabelledAndNeverAsPatterns() {
    let report = InsightsEngine.report(InsightsInput(today: seamToday, journal: journal()))
    #expect(!report.descriptions(for: "wine").isEmpty)
    #expect(report.patterns(for: "wine").isEmpty)
    #expect(Description.label == "Description, not a finding")
}

@Test func urgesAreNeverATargetAndLateNodesWaitFor180Days() {
    #expect(!LinkNode.urge.canBeTarget && LinkNode.habit("wine").canBeTarget)
    #expect(LinkNode.load.fromDays == 180 && LinkNode.sleepAmount.fromDays == 90)
    #expect(LagWindow.windows(days: 100) == [.sameDay, .previousDay])
    #expect(LagWindow.windows(days: 200).count == 4 && LagWindow.windows(days: 400).count == 6)
}

@Test func theGeneratorRepeats() {
    var a = SplitMix64(seed: 7)
    var b = SplitMix64(seed: 7)
    #expect((0..<5).map { _ in a.next() } == (0..<5).map { _ in b.next() })
    var zero = SplitMix64(seed: 0)
    #expect(zero.next() == 0xE220_A839_7B1D_CDAF)
}

@Test func aMarkedDateComparesTheFourWeeksEachSide() {
    let j = journal()
    let marked = Chapters.compare("wine", around: seamToday.adding(days: -40), journal: j, today: seamToday)
    #expect(marked.before != nil && marked.after != nil)
    #expect(marked.line == "1.3 a day before. 1.3 a day after.")
    let early = Chapters.compare("wine", around: seamToday.adding(days: -110), journal: j, today: seamToday)
    #expect(early.before == nil && early.after != nil)
    let recent = Chapters.compare("wine", around: seamToday.adding(days: -5), journal: j, today: seamToday)
    #expect(recent.after == nil && recent.line == "1.3 a day before.")
}

// MARK: The weekly windows wait for the next open

@Test func aWeekIsReadyFromSunday1700AndWaitsHoweverLateTheOpen() {
    let sunday = DayKey(year: 2026, month: 12, day: 13)!
    let monday = sunday.adding(days: -6)
    #expect(WeekWindow.latestReady(at: when(sunday, 16, 59), days: zoneModel) == monday.adding(days: -7))
    #expect(WeekWindow.latestReady(at: when(sunday, 18), days: zoneModel) == monday)
    #expect(WeekWindow.latestReady(at: when(sunday.adding(days: 4), 9), days: zoneModel) == monday)

    let first = WeekWindow.open(at: when(sunday, 18), days: zoneModel, lastBuilt: monday.adding(days: -7))
    #expect(first.build == monday && first.skipped.isEmpty)
    let again = WeekWindow.open(at: when(sunday.adding(days: 4), 9), days: zoneModel, lastBuilt: monday)
    #expect(again.build == nil)
    let late = WeekWindow.open(at: when(sunday.adding(days: 10), 9), days: zoneModel, lastBuilt: monday.adding(days: -14))
    #expect(late.build == monday.adding(days: 7) && late.skipped == [monday.adding(days: -7), monday])
}

@Test func aClockMovedAcrossAZoneNeverBuildsAWeekTwice() {
    let sunday = DayKey(year: 2026, month: 12, day: 13)!
    let monday = sunday.adding(days: -6)
    let instant = when(sunday, 18)
    let auckland = DayModel(timeZone: TimeZone(identifier: "Pacific/Auckland")!)
    let there = WeekWindow.open(at: instant, days: auckland, lastBuilt: monday)
    #expect(there.build == nil)
    let honolulu = DayModel(timeZone: TimeZone(identifier: "Pacific/Honolulu")!)
    #expect(WeekWindow.open(at: instant, days: honolulu, lastBuilt: monday).build == nil)
}

@Test func theCardLeadsWithTheBusiestHabitAndItsTwoNumbers() {
    let monday = DayKey(year: 2026, month: 12, day: 7)!
    let urges = [
        UrgeMoment(habitID: "wine", at: when(monday, 19), strength: 3, outcome: .passed),
        UrgeMoment(habitID: "wine", at: when(monday.adding(days: 2), 19), strength: 4, outcome: .hadOne),
        UrgeMoment(habitID: "wine", at: when(monday.adding(days: 9), 19), strength: 4, outcome: .passed),
    ]
    let card = WeeklyCard(week: monday, journal: journal(), urges: urges)
    #expect(card.headline?.habitID == "wine" && card.headline?.total == 9 && card.headline?.usual == 9)
    #expect(card.headline?.comparison.line == "1.3 a day. Usually 1.3.")
    #expect(card.headline?.urges?.line == "2 urges this week, 1 passed")
    #expect(card.others.isEmpty && card.patterns.isEmpty)
}

// MARK: Call it

@Test func aGuessIsOpenAnyDayOfItsWeekAndEveryGuessIsScored() {
    let monday = DayKey(year: 2026, month: 12, day: 7)!
    #expect(CallIt.open(monday, today: monday) && CallIt.open(monday, today: monday.adding(days: 6)))
    #expect(!CallIt.open(monday, today: monday.adding(days: 7)) && !CallIt.open(monday.adding(days: 1), today: monday.adding(days: 1)))
    #expect(CallIt.valid(low: 8, high: 8) && !CallIt.valid(low: 9, high: 8))
    #expect(CallIt.practice(today: seamToday).count == 8 && CallIt.practice(today: seamToday).last == DayKey(year: 2026, month: 12, day: 7))

    let calls = [
        WeekCalls(week: monday, guesses: [CallGuess(habitID: "wine", low: 8, high: 10, madeOn: monday)]),
        WeekCalls(week: monday.adding(days: -7), guesses: [CallGuess(habitID: "wine", low: 4, high: 6, madeOn: monday.adding(days: -3))]),
        WeekCalls(week: monday.adding(days: -14), guesses: [CallGuess(habitID: "coffee", low: 1, high: 2, madeOn: monday.adding(days: -14))]),
        WeekCalls(week: monday.adding(days: 7), guesses: [CallGuess(habitID: "wine", low: 8, high: 10, madeOn: monday.adding(days: 7))]),
    ]
    let score = CallIt.score("wine", calls: calls, journal: journal(), today: seamToday)
    #expect(score == CallScore(scored: 2, held: 1, late: 1, lean: nil))
    #expect(CallIt.lineTop("wine", journal: journal(), today: seamToday) == 14)
}

// MARK: The year and the letter's spans

@Test func theYearIsInSeasonFromDecemberToMidJanuary() {
    #expect(Year.inSeason(DayKey(year: 2026, month: 12, day: 1)!) == 2026)
    #expect(Year.inSeason(DayKey(year: 2027, month: 1, day: 15)!) == 2026)
    #expect(Year.inSeason(DayKey(year: 2027, month: 1, day: 16)!) == nil)
    #expect(Year.inSeason(DayKey(year: 2026, month: 11, day: 30)!) == nil)
    let cards = Year.cards(2026, journal: journal(), today: seamToday)
    #expect(cards.first == .journal(entries: 154, days: 120))
    #expect(cards.count == 2)
}

@Test func aLetterCoversMonthsBackOrThisYear() {
    #expect(LetterSpan.usual(seamToday) == .thisYear && LetterSpan.usual(DayKey(year: 2026, month: 6, day: 2)!) == .threeMonths)
    #expect(LetterSpan.thisYear.range(today: seamToday) == DayKey(year: 2026, month: 1, day: 1)!...seamToday)
    #expect(LetterSpan.year.range(today: seamToday).lowerBound == DayKey(year: 2025, month: 12, day: 21)!)
    let march31 = DayKey(year: 2026, month: 3, day: 31)!
    #expect(LetterSpan.month.range(today: march31).lowerBound == DayKey(year: 2026, month: 3, day: 1)!)
    #expect(LetterSpan.allCases.map(\.name) == ["1 month", "3 months", "6 months", "12 months", "This year"])
}

@Test func theStripLineReadsTheModelsOwnThreshold() {
    let progress = ModelProgress(unit: .days, needs: LinkModel.showsFromDays, has: 41)
    #expect(progress.line == "Patterns need 90 days. You have 41.")
    #expect(ModelOutputs().report == nil)
}
