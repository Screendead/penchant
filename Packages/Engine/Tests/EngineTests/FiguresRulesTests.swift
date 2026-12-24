import Foundation
import Testing
@testable import Engine
import Store

// usualByNow, plainComparison and the descriptions have no Dart oracle; these pin the plan's rules
// (insights-and-models.md 2, 4a and 4b) as this package reads them.

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)

private func at(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
}

private let today = DayKey(year: 2026, month: 3, day: 20)!  // a Friday
private let created = HabitInfo(id: "h", createdAt: at(DayKey(year: 2025, month: 6, day: 1)!, 12), archived: false)

private func journal(_ uses: [HabitUse], habit: HabitInfo = created) -> JournalDays {
    JournalDays(dayModel: model, habits: [habit], uses: uses)
}

private func use(_ day: DayKey, _ hour: Int, _ measure: Double = 1, triggers: [String] = []) -> HabitUse {
    HabitUse(habitID: "h", at: at(day, hour), measure: measure, triggers: triggers)
}

@Test func usualByNowIsTheMedianOfTheSameWeekdayByThisTime() {
    // Fridays 1 to 6 weeks back: 2, 4, 6, 8, 10, 12 logged by 18:00, and more later each evening.
    var uses: [HabitUse] = []
    for week in 1...6 {
        let day = today.adding(days: -7 * week)
        uses.append(use(day, 9, Double(2 * week)))
        uses.append(use(day, 22, 5))
    }
    uses.append(use(today.adding(days: -1), 9, 50))  // a Thursday never counts
    let j = journal(uses)
    #expect(j.usualByNow("h", at: at(today, 18)) == 7)
    // Before any use that day, each counted Friday had nothing by then.
    #expect(j.usualByNow("h", at: at(today, 8)) == 0)
    #expect(j.usualByNow("h", at: at(today, 23)) == 12)
}

@Test func usualByNowNeedsFourDaysSinceTheFirstUse() {
    let three = (1...3).map { use(today.adding(days: -7 * $0), 9) }
    #expect(journal(three).usualByNow("h", at: at(today, 18)) == nil)
    let four = (1...4).map { use(today.adding(days: -7 * $0), 9) }
    #expect(journal(four).usualByNow("h", at: at(today, 18)) == 1)
    // A Friday after the first use with nothing logged counts as zero: 0, 0, 1, 3.
    let gap = [use(today.adding(days: -28), 9), use(today.adding(days: -7), 9, 3)]
    #expect(journal(gap).usualByNow("h", at: at(today, 18)) == 0.5)
    #expect(journal([]).usualByNow("h", at: at(today, 18)) == nil)
}

@Test func comparisonBands() {
    #expect(Comparison.band(perDay: 1.4, usual: 1.5) == .aboutUsual)
    #expect(Comparison.band(perDay: 3.45, usual: 3.0) == .aboutUsual)  // within 0.5 a day
    #expect(Comparison.band(perDay: 11.5, usual: 10) == .aboutUsual)  // exactly 15%
    #expect(Comparison.band(perDay: 11.6, usual: 10) == .bitAbove)
    #expect(Comparison.band(perDay: 15, usual: 10) == .bitAbove)  // exactly 50%
    #expect(Comparison.band(perDay: 15.1, usual: 10) == .wellAbove)
    #expect(Comparison.band(perDay: 6, usual: 10) == .bitBelow)
    #expect(Comparison.band(perDay: 4.9, usual: 10) == .wellBelow)
    #expect(Comparison.band(perDay: 0, usual: 0) == .aboutUsual)
    #expect(Comparison.band(perDay: 0.4, usual: 0) == .wellAbove)
    // A rare habit is judged by the week: one more is about the same, one a week turning four is not.
    #expect(Comparison.band(perDay: 2.0 / 7, usual: 1.0 / 7) == .aboutUsual)
    #expect(Comparison.band(perDay: 4.0 / 7, usual: 1.0 / 7) == .wellAbove)
    #expect(Comparison.band(perDay: 1.0 / 7, usual: 4.0 / 7) == .wellBelow)
    // Both sides of 2 a day read alike.
    #expect(Comparison.band(perDay: 1.99, usual: 1.5) == .aboutUsual && Comparison.band(perDay: 2.01, usual: 1.52) == .aboutUsual)
    #expect(Comparison.band(perDay: 1.99, usual: 1.4) == .bitAbove && Comparison.band(perDay: 2.01, usual: 1.4) == .bitAbove)
    #expect(Comparison.band(perDay: 1, usual: 0) == .wellAbove)
}

@Test func plainComparisonAgainstTheFourWeeksBefore() {
    // 1 a day for the 28 days before the span, 2 a day in the 7-day span.
    let spanStart = today.adding(days: -6)
    let uses = (1...28).map { use(spanStart.adding(days: -$0), 20) } + (0..<7).map { use(spanStart.adding(days: $0), 20, 2) }
    let c = journal(uses).plainComparison("h", span: spanStart...today)
    #expect(c.perDay == 2 && c.usualPerDay == 1 && c.band == .wellAbove)
    #expect(c.line == "2 a day. Usually 1.")
    #expect(c.answer == "Yes, quite a lot more. 2 a day. Usually 1.")
}

@Test func plainComparisonWithoutTwoWeeksOfHistoryIsTheNumberAlone() {
    let new = HabitInfo(id: "h", createdAt: at(today.adding(days: -19), 12), archived: false)
    let spanStart = today.adding(days: -6)
    let uses = (0..<20).map { use(today.adding(days: -$0), 20, 1.8) }
    let c = journal(uses, habit: new).plainComparison("h", span: spanStart...today)
    #expect(c.usualPerDay == nil && c.band == nil)
    #expect(c.line == "1.8 a day.")
    #expect(c.answer == "1.8 a day.")
}

@Test func numbersInTheLine() {
    #expect(Comparison.number(1.44) == "1.4")
    #expect(Comparison.number(2.0) == "2")
    #expect(Comparison.number(0.25) == "0.3")
    #expect(Comparison.number(1.96) == "2")
}

@Test func descriptionsNeedTheirFloors() {
    // 13 days used: nothing.
    let few = (0..<13).map { use(today.adding(days: -$0), 20, triggers: ["feeling/stressed"]) }
    #expect(journal(few).descriptions("h", today: today).isEmpty)

    // 20 evenings at 20:00, 12 of them stressed; Saturdays hold the most.
    var uses = (0..<20).map { use(today.adding(days: -$0), 20, triggers: $0 < 12 ? ["feeling/stressed"] : []) }
    uses += (1...10).map { use(today.adding(days: -$0 * 7 + 1), 21) }  // ten more on Saturdays, two of them days above
    let d = journal(uses).descriptions("h", today: today).map(\.description)
    #expect(d.map(\.kind) == [.weekdays([5]), .hours(from: 19), .triggerShare("feeling/stressed")])
    #expect(d[0].text == "Saturdays hold 12 of 30 entries in the last 90 days.")
    #expect(d[1].text == "30 of 30 entries fall between 19:00 and 22:00 in the last 90 days.")
    #expect(d[2].text == "Stressed comes with 40% of entries: 12 of 30 in the last 90 days.")

    // A caller holding fewer days says so.
    #expect(journal(uses).descriptions("h", today: today, span: 28)[0].description.text.hasSuffix("in the last 28 days."))

    // Nine stressed entries is under the slice floor.
    let nine = (0..<20).map { use(today.adding(days: -$0), 20, triggers: $0 < 9 ? ["feeling/stressed"] : []) }
    #expect(!journal(nine).descriptions("h", today: today).contains { $0.description.kind == .triggerShare("feeling/stressed") })
}

@Test func noJudgementOrCauseWordsInTheTemplates() throws {
    let banned = ["good", "well done", "only", "too much", "careful", "makes", "leads to", "because", "great", "bad"]
    let uses = (0..<30).map { use(today.adding(days: -$0), 20, triggers: ["feeling/stressed"]) }
    var texts = journal(uses).descriptions("h", today: today).map(\.description.text) + [Description.label]
    for (perDay, usual) in [(1.0, 1.0), (1.3, 1.0), (1.0, 1.3), (3.0, 1.0), (1.0, 3.0)] {
        let band = Comparison.band(perDay: perDay, usual: usual)
        texts.append(Comparison(perDay: perDay, usualPerDay: usual, band: band).answer)
    }
    for text in texts {
        for word in banned {
            #expect(!text.lowercased().contains(word), "\(text) holds \(word)")
        }
    }
}
