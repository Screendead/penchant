import Foundation
import Testing
import Engine
import Store

// The chart card and the spec's wire shape, worked by hand. The figure functions under them are pinned by
// 20-figures.json and 29-figure-registry.json.

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)
private let today = DayKey(year: 2026, month: 3, day: 20)!

private func at(_ day: DayKey, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

private func habit(
    _ id: String, _ category: String, price: Double? = nil, unit: String = "glasses", one: String = "glass"
) -> FigureHabit {
    FigureHabit(
        info: HabitInfo(id: id, createdAt: at(DayKey(year: 2025, month: 6, day: 1)!, 12), archived: false), name: id,
        category: category, costPerUnit: price, currency: price == nil ? nil : "GBP", unitLabel: unit,
        unitSingular: one)
}

private let habits = [habit("Wine", "alcohol", price: 6.5), habit("Beer", "alcohol"), habit("Coffee", "caffeine", unit: "cups", one: "cup")]

/// Wine 2 a day for the last 28 days and 1 a day the 28 before; Beer 1 on each of the last 3 days; Coffee 3 today.
private let book: FigureBook = {
    var uses: [HabitUse] = []
    for back in 0..<56 {
        uses.append(HabitUse(habitID: "Wine", at: at(today.adding(days: -back), 20), measure: back < 28 ? 2 : 1))
    }
    for back in 0..<3 { uses.append(HabitUse(habitID: "Beer", at: at(today.adding(days: -back), 19), measure: 1)) }
    uses.append(HabitUse(habitID: "Coffee", at: at(today, 8), measure: 3))
    return FigureBook(
        days: JournalDays(dayModel: model, habits: habits.map(\.info), uses: uses), habits: habits, today: today)
}()

@Test func spendIsTheMeasureTimesThePriceAndLeavesOutUnpricedHabits() {
    let wine = book.value(.spend, .init(.habit, id: "Wine", measure: .spend), rangeDays: 7, at: at(today, 21))
    #expect(wine == .amount(7 * 2 * 6.5))
    let alcohol = book.value(.spend, .init(.category, id: "alcohol", measure: .spend), rangeDays: 7, at: at(today, 21))
    #expect(alcohol == .amount(7 * 2 * 6.5))
}

@Test func groupTotalsInTheOrderTheirFirstHabitWasMade() {
    let groups = book.value(.groupTotals, .init(.habit, id: "Wine"), rangeDays: 7, at: at(today, 21))
    #expect(groups == .groups([GroupTotal(category: "alcohol", total: 14 + 3), GroupTotal(category: "caffeine", total: 3)]))
}

@Test func theChartCardForTwentyEightDaysAgainstTheFourWeeksBefore() {
    let card = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 28), book: book)
    #expect(card.label == "Wine, last 28 days")
    #expect(card.figure == "56 glasses")
    #expect(card.comparison?.line == "2 a day. Usually 1.")
    #expect(card.comparison?.band == .wellAbove)
    #expect(card.series.count == 1 && card.series[0].values == [Double](repeating: 2, count: 28))
    #expect(card.starts.first == today.adding(days: -27) && card.stepDays == 1)
}

@Test func aCategorySumsItsHabitsAndAComparedSeriesIsDrawnBeside() {
    let card = ChartFigures(
        ChartSpec(series: [.init(.category, id: "alcohol")], rangeDays: 7, compare: .init(.habit, id: "Coffee")),
        book: book)
    #expect(card.label == "Last 7 days" && card.figure.isEmpty)
    let alone = ChartFigures(ChartSpec(series: [.init(.category, id: "alcohol")], rangeDays: 7), book: book)
    #expect(alone.label == "Alcohol, last 7 days" && alone.figure == "17 glasses")
    #expect(card.series.map(\.name) == ["Alcohol", "Coffee"])
    #expect(card.series[0].values == [2, 2, 2, 2, 3, 3, 3])
    #expect(card.series[1].values == [0, 0, 0, 0, 0, 0, 3])
}

@Test func longRangesGoWeeklyAndMoodHasNothingToDrawYet() {
    let long = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 120), book: book)
    #expect(long.stepDays == 7 && long.starts.count == 17)
    let mood = ChartFigures(ChartSpec(series: [.init(.mood)]), book: book)
    #expect(mood.empty && mood.comparison == nil)
}

@Test func theSpecReadsTheWireAndTheStoredShapeAlike() throws {
    func decode(_ json: String) throws -> ChartSpec { try JSONDecoder().decode(ChartSpec.self, from: Data(json.utf8)) }
    let wire = try decode(#"{"series":[{"habit":"Wine"},{"category":"alcohol","measure":"spend"}],"range":"this month","compare":"previous month"}"#)
    #expect(wire.series == [.init(.habit, id: "Wine"), .init(.category, id: "alcohol", measure: .spend)])
    #expect(wire.span == .month && wire.comparePrevious && wire.compare == nil && wire.view == .line)
    let stored = try decode(#"{"series":[{"kind":"habit","id":"Wine","measure":"count"}],"view":"hours","line":false}"#)
    #expect(stored == ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: nil, view: .hours))
    #expect(try decode(#"{"series":[{"habit":"Wine"}],"range":"1y","compare":{"mood":true}}"#).rangeDays == 365)
    #expect(try decode(#"{"series":[{"habit":"Wine"}],"range":"all"}"#).rangeDays == nil)
    #expect(throws: DecodingError.self) { try decode(#"{"series":[{"nutrient":"protein"}]}"#) }
    var spec = wire
    spec.snapshot = .init(figure: "56 glasses", values: [1, 2], at: 1_766_000_000_000)
    #expect(try JSONDecoder().decode(ChartSpec.self, from: JSONEncoder().encode(spec)) == spec)
}

@Test func thePreviousSpanIsTheWholeMonthBeforeOrAsManyDaysBefore() {
    let month = ChartSpec(series: [.init(.habit, id: "Wine")], span: .month, comparePrevious: true)
    #expect(month.rangeDays(today: today) == 20)
    #expect(month.previousRange(today: today)! == (DayKey(year: 2026, month: 2, day: 1)!, 28))
    let card = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 28, span: nil, comparePrevious: true), book: book)
    #expect(card.series.count == 2 && card.series[1].previous)
    #expect(card.series[1].values == [Double](repeating: 1, count: 28))
    #expect(card.previousFigure == "28 glasses")
    let snap = card.snapshot(at: Date(timeIntervalSince1970: 1))
    #expect(!card.changed(since: snap) && snap.at == 1000)
}

@Test func severalSeriesInOneUnitHeadlineTheirTotalAndMixedUnitsHeadlineNone() {
    let drinks = ChartFigures(
        ChartSpec(series: [.init(.habit, id: "Beer"), .init(.habit, id: "Wine")], rangeDays: 28, span: nil, comparePrevious: true),
        book: book)
    #expect(drinks.label == "Alcohol, last 28 days")
    #expect(drinks.figure == "59 glasses")
    #expect(drinks.previousFigure == "28 glasses")
    #expect(drinks.series.last!.values == [Double](repeating: 1, count: 28))
    #expect(drinks.comparison?.perDay == 59.0 / 28)
    let mixed = ChartFigures(
        ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 28, compare: .init(.habit, id: "Coffee")), book: book)
    #expect(mixed.label == "Last 28 days" && mixed.figure.isEmpty && mixed.comparison == nil)
    #expect(mixed.series.map(\.name) == ["Wine", "Coffee"])
    #expect(mixed.summary.hasPrefix("Last 28 days: Wine ") && mixed.summary.contains(", Coffee "))
    let spread = ChartFigures(
        ChartSpec(series: [.init(.habit, id: "Wine"), .init(.habit, id: "Tea")], rangeDays: 1),
        book: FigureBook(days: book.days, habits: habits + [habit("Tea", "caffeine")], today: today))
    #expect(spread.label == "Wine and Tea, last 1 days" && spread.figure == "2 glasses")
    let one = ChartFigures(ChartSpec(series: [.init(.habit, id: "Beer")], rangeDays: 1), book: book)
    #expect(one.figure == "1 glass")
}

@Test func aMonthSoFarIsSetAgainstTheSameDaysOfTheMonthBefore() {
    let card = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], span: .month, comparePrevious: true), book: book)
    #expect(card.figure == "40 glasses")
    #expect(card.previousLabel == "Same days last month" && card.previousFigure == "20 glasses")
    #expect(card.series[1].previous && card.series[1].values.count == 20)
    let whole = ChartFigures(
        ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 28, span: nil, comparePrevious: true), book: book)
    #expect(whole.previousLabel == "28 days before" && whole.previousFigure == "28 glasses")
}

@Test func labelsThatDifferTotalUnderTheirSharedBaseUnitAndOtherwiseNotAtAll() {
    func based(_ h: FigureHabit, _ base: String) -> FigureHabit {
        FigureHabit(
            info: h.info, name: h.name, category: h.category, unitLabel: h.unitLabel, unitSingular: h.unitSingular,
            baseUnit: base)
    }
    let mixed = [
        based(habit("Wine", "alcohol"), "drink"), based(habit("Beer", "alcohol", unit: "drinks", one: "drink"), "drink"),
        based(habit("Coffee", "caffeine", unit: "cups", one: "cup"), "item"),
    ]
    let drinksBook = FigureBook(days: book.days, habits: mixed, today: today)
    let drinks = ChartFigures(
        ChartSpec(series: [.init(.habit, id: "Beer"), .init(.habit, id: "Wine")], rangeDays: 1), book: drinksBook)
    #expect(drinks.figure == "3 drinks")
    let none = ChartFigures(
        ChartSpec(series: [.init(.habit, id: "Wine"), .init(.habit, id: "Coffee")], rangeDays: 1), book: drinksBook)
    #expect(none.figure.isEmpty)
}
