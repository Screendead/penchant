import Foundation
import Testing
import Engine
import Store

// Trends' selection and the chart spec are one thing in two shapes: a coach chart's tap must open Trends on what
// the card drew, and the kept selection must survive a launch.

private let today = DayKey(year: 2026, month: 12, day: 20)!

@Test func aSelectionDrawsAsOneSpecAndComesBackFromIt() throws {
    var selection = TrendsSelection(habit: "wine")
    selection.range = .year
    selection.bucket = .week
    selection.compared = ["beer", "cider", "gin", "rum"]
    selection.mood = true
    let spec = selection.spec
    #expect(spec.series.map(\.id) == ["wine", "beer", "cider", "gin"])
    #expect(spec.rangeDays == 365 && spec.bucket == .week && spec.compare?.kind == .mood && spec.line)
    let back = try #require(TrendsSelection(spec, today: today))
    #expect(back.subject == selection.subject && back.range == .year && back.bucket == .week && back.mood)
    #expect(back.compared == ["beer", "cider", "gin"])

    let wire = try JSONDecoder().decode(ChartSpec.self, from: JSONEncoder().encode(spec))
    #expect(wire.bucket == .week)
    let kept = try JSONDecoder().decode(TrendsSelection.self, from: JSONEncoder().encode(selection))
    #expect(kept == selection)
}

@Test func spendAndUnitsDrawNoComparedSeries() {
    var selection = TrendsSelection(subject: .init(.habit, id: "wine", measure: .spend))
    selection.compared = ["beer"]
    selection.weight = true
    #expect(selection.spec.series.count == 1 && selection.spec.compare == nil)
}

// The words beside the chart: what a person reads as the number, and what a group leaves out of it.

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)

private func at(_ day: DayKey, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

private let created = at(today.adding(days: -400), 12)
private let wine = FigureHabit(
    info: HabitInfo(id: "wine", createdAt: created, archived: false), name: "Wine", category: "alcohol",
    costPerUnit: 6, currency: "GBP", unitLabel: "glasses", unitSingular: "glass",
    strength: FigureStrength(unit: .ukUnit, servingMl: 250, abv: 12))
private let cider = FigureHabit(
    info: HabitInfo(id: "cider", createdAt: created, archived: false), name: "Cider", category: "alcohol",
    unitLabel: "pints", unitSingular: "pint")

/// Two glasses every evening for 60 days, one of them at 01:00 the morning after; a pint of cider on each of the
/// last 10 days.
private let uses: [HabitUse] = (1...60).flatMap { back -> [HabitUse] in
    let day = today.adding(days: -back)
    return [
        HabitUse(habitID: "wine", at: at(day, 21), measure: 1, triggers: back <= 5 ? ["social/friends", "feeling"] : []),
        HabitUse(habitID: "wine", at: at(day.adding(days: 1), 1), measure: 1, triggers: back <= 3 ? ["body"] : []),
    ]
} + (0..<10).map { HabitUse(habitID: "cider", at: at(today.adding(days: -$0), 18), measure: 1) }

private let book = FigureBook(
    days: JournalDays(
        dayModel: model, habits: [wine.info, cider.info], uses: uses.sorted { $0.at < $1.at }, counting: .evening),
    habits: [wine, cider], today: today)

@Test func theFigureIsTheChartsDailyAverageNamedOnce() {
    let figures = TrendsFigures.make(TrendsSelection(habit: "wine"), book: book)
    // Today has had nothing yet: 29 evenings of two glasses over 30 days.
    #expect(figures.figure == "1.9" && figures.basis == "glasses a day")
    #expect(figures.usual == "Usually 2.")
    #expect(figures.unitNote == nil && figures.leftOut.isEmpty)

    var weekly = TrendsSelection(habit: "wine")
    weekly.bucket = .week
    // 28 days in four whole weeks, so the figure matches the bars drawn.
    #expect(TrendsFigures.make(weekly, book: book).figure == Comparison.number(54.0 / 28))
}

/// 101 days is fourteen weeks and three days: the first three once fell off a chart drawn a bar a week.
@Test func theWholeJournalCountsItsFirstPartWeek() {
    let first = today.adding(days: -100)
    let habit = FigureHabit(info: HabitInfo(id: "tea", createdAt: at(first, 9), archived: false), name: "Tea", category: "caffeine", unitLabel: "cups", unitSingular: "cup")
    let whole = FigureBook(
        days: JournalDays(dayModel: model, habits: [habit.info], uses: (0...100).map {
            HabitUse(habitID: "tea", at: at(first.adding(days: $0), 18), measure: 1)
        }, counting: .evening), habits: [habit], today: today)
    var all = TrendsSelection(habit: "tea")
    all.range = .all
    let chart = ChartFigures(all.spec, book: whole)
    #expect(chart.stepDays == 7 && chart.starts.count == 15 && chart.figure == "101 cups")
    #expect(chart.label.contains("since 11 Sep"))
    #expect(TrendsFigures.make(all, book: whole).figure == "1")
}

@Test func spendIsMoneyAndUnitsSayWhatAUnitIs() {
    let spend = TrendsFigures.make(TrendsSelection(subject: .init(.habit, id: "wine", measure: .spend)), book: book)
    #expect(spend.figure == "£11.60" && spend.basis == "a day" && spend.usual == "Usually £12.00.")
    let units = TrendsFigures.make(TrendsSelection(subject: .init(.habit, id: "wine", measure: .units)), book: book)
    #expect(units.basis == "units a day" && units.unitNote == "A unit is 8 g of alcohol.")
}

@Test func aUnitsGroupLeavesOutAHabitWithNoStrengthAndSaysSo() {
    let group = TrendsSelection(subject: .init(.category, id: "alcohol", measure: .units))
    let figures = TrendsFigures.make(group, book: book)
    #expect(figures.leftOut == ["Cider has no strength, so it's not in this total"])
    let wineOnly = TrendsFigures.make(TrendsSelection(subject: .init(.habit, id: "wine", measure: .units)), book: book)
    #expect(figures.figure == wineOnly.figure)
    #expect(TrendsFigures.groups(book).map(\.measure) == [.units, .spend])
    // Glasses and pints share no unit, so the count has no sum.
    #expect(TrendsFigures.make(TrendsSelection(subject: .init(.category, id: "alcohol")), book: book).figure == "")
}

@Test func theReadoutNamesABucketAndTheLateDrinksInIt() throws {
    let yesterday = try #require(TrendsFigures.readout(TrendsSelection(habit: "wine"), bucket: 28, book: book))
    #expect(yesterday.when == "Sat 19 Dec" && yesterday.amount == "2 glasses" && yesterday.day == today.adding(days: -1))
    #expect(yesterday.late == "1 after midnight counted to this evening")
    let now = try #require(TrendsFigures.readout(TrendsSelection(habit: "wine"), bucket: 29, book: book))
    #expect(now.when == "Today" && now.amount == "0 glasses" && now.late == nil)

    var weekly = TrendsSelection(habit: "wine")
    weekly.bucket = .week
    let week = try #require(TrendsFigures.readout(weekly, bucket: 3, book: book))
    #expect(week.when == "This week" && week.amount == "12 glasses" && week.day == nil)
    #expect(try #require(TrendsFigures.readout(weekly, bucket: 0, book: book)).when == "Week of 23 Nov")
    #expect(TrendsFigures.readout(weekly, bucket: 4, book: book) == nil)
}

@Test func whatSetItOffCountsEntriesWhateverTheMeasure() {
    let breakdown = TriggerBreakdown.make(TrendsSelection(subject: .init(.habit, id: "wine", measure: .spend)), book: book)
    #expect(breakdown.tagged == 8)
    #expect(breakdown.areas == [
        .init(label: "Feeling", entries: 5), .init(label: "Who was there", entries: 5), .init(label: "Body", entries: 3),
    ])
}

@Test func theHourRingCoversTheWholeRangePicked() {
    let year = ChartFigures(ChartSpec(series: [.init(.habit, id: "wine")], rangeDays: 365, view: .hours), book: book)
    #expect(year.series[0].values[21] == 60 && year.series[0].values[1] == 60)
}

// The figures over the chart, against the frozen app's own arithmetic (`usage_series.dart`, `trends_sheet.dart`).

@Test func theFiguresOverTheChartAreTheOlderApps() throws {
    var selection = TrendsSelection(habit: "wine")
    let daily = try #require(TrendsStats.make(selection, book: book))
    // 29 evenings of two glasses, and none yet today.
    #expect(daily.total.value == "58" && daily.total.unit == "glasses" && daily.total.detail == "last 30 days")
    #expect(daily.average.value == "1.9" && daily.average.detail == "a day")
    #expect(daily.peak.value == "2" && daily.peak.detail == "Sat 21 Nov")
    #expect(daily.over(HabitLine(amount: 1, period: .day))?.value == "29")
    // On the line is not over it, and a week's line says nothing of days.
    #expect(daily.over(HabitLine(amount: 2, period: .day))?.value == "0")
    #expect(daily.over(HabitLine(amount: 10, period: .week)) == nil)
    #expect(daily.spend.map(\.value) == ["£72.00", "£348.00"])
    // A glass is 250 ml at 12%: 3 units.
    #expect(daily.units.map(\.value) == ["36.0", "174.0"] && daily.withoutStrength == 0)

    selection.bucket = .week
    let weekly = try #require(TrendsStats.make(selection, book: book))
    #expect(weekly.total.value == "54" && weekly.total.detail == "last 28 days")
    #expect(weekly.average.value == "13.5" && weekly.average.detail == "a week")
    #expect(weekly.over(HabitLine(amount: 13, period: .week))?.value == "3")
    #expect(weekly.spend.first?.value == "£72.00")

    selection.bucket = nil
    selection.range = .days7
    let week = try #require(TrendsStats.make(selection, book: book))
    #expect(week.total.value == "12" && week.spend.count == 1 && week.units.count == 1)

    let cider = try #require(TrendsStats.make(TrendsSelection(habit: "cider"), book: book))
    #expect(cider.spend.isEmpty && cider.units.isEmpty && cider.peak.detail == "Fri 11 Dec")
}

@Test func thePickedAverageIsTheOneDrawn() {
    var selection = TrendsSelection(habit: "wine")
    let own = drawnChart(selection)
    #expect(own.window == 7 && own.series[0].average.last == 12.0 / 7)
    selection.window = 3
    #expect(drawnChart(selection).series[0].average.last == 4.0 / 3)
    selection.window = 1
    #expect(drawnChart(selection).series[0].average.isEmpty)
}

private func drawnChart(_ selection: TrendsSelection) -> ChartFigures {
    ChartFigures(selection.spec, book: book, window: selection.window)
}

@Test func causesCountTheEveningAsTheChartDoes() {
    let shares = TriggerBreakdown.shares(TrendsSelection(habit: "wine"), book: book)
    // Yesterday's 01:00 glass is the evening before's: two tagged that evening, none on today.
    #expect(shares.tagged.suffix(2) == [2, 0])
}
