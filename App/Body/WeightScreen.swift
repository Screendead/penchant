import Actions
import Charts
import Engine
import Kit
import Store
import SwiftUI

/// How much of the history the chart shows.
enum WeightRange: Int, CaseIterable, Hashable {
    case month = 1, quarter = 3, year = 12, all = 0

    var title: String {
        switch self {
        case .month: "1 month"
        case .quarter: "3 months"
        case .year: "1 year"
        case .all: "All"
        }
    }
}

/// Weight: the trend and its chart over a range (weigh-ins filled, Health's body mass hollow), body fat by tape and by
/// scale, and every weigh-in, each opening to correct, move or delete it.
struct WeightScreen: View {
    /// Health's daily body mass; nil reads Health. Renders pass their own.
    var healthDays: [(day: DayKey, kg: Double)]? = nil

    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(\.health) private var health
    @State private var readHealth: [BodyDay] = []
    @State private var range = WeightRange.quarter
    @State private var everyOne = false

    /// How far back Health is read.
    private static let healthYears = 5
    /// Weigh-ins listed before "Earlier weigh-ins".
    private static let listed = 10

    var body: some View {
        let logged = journal.weighIns.sorted { $0.weighIn.atMs < $1.weighIn.atMs }
        let weighIns = logged.map(\.weighIn)
        let series = WeightTrend.series(weighIns, healthDays: healthDays ?? readHealth.compactMap { d in d.kg.map { (d.day, $0) } }, zone: journal.timeZone)
        let trend = WeightTrend.trend(series)
        Page("Food", back: { navigator.back() }) {
            Text("Weight").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let last = series.last, let now = trend.last {
                Segments("Range", WeightRange.allCases.map { .init($0, $0.title) }, selected: range) { range = $0 }.padding(.top, Space.l)
                CardGroup("Trend") {
                    Text(BodyWords.mass(now, settings.units, journal)).type(TrainType.numeralL)
                        .accessibilityLabel("Trend \(BodyWords.mass(now, settings.units, journal))")
                    Text(latestWords(last)).type(TypeScale.body, .muted).padding(.top, Space.xxs)
                    WeightChart(points: series, trend: trend, units: settings.units, range: range, today: journal.today, days: journal.days, zone: journal.timeZone)
                        .padding(.top, Space.l)
                }
            } else {
                EmptyPlace("No weigh-ins yet", art: .scale)
            }
            PrimaryButton("Weigh in") { navigator.start(.weight) }.padding(.top, Space.l)
            let tape = journal.bodyFat(newestFirst: weighIns.reversed())
            let scale = readHealth.last { $0.fat != nil }
            if tape != nil || scale != nil {
                CardGroup("Body fat, estimated") {
                    if let tape { FatFigure(pct: tape.pct, words: "Tape measure · \(dayWords(tape.atMs))") }
                    if let scale, let fat = scale.fat {
                        FatFigure(pct: fat * 100, words: "Scale, from Apple Health · \(dayWords(scale.day))").padding(.top, tape == nil ? 0 : Space.l)
                    }
                }
            }
            if !weighIns.isEmpty {
                let newest = Array(logged.reversed())
                RowGroup("Every weigh-in") {
                    ForEach(newest.prefix(everyOne ? newest.count : Self.listed), id: \.id) { id, w in
                        LinkRow(
                            dayWords(w.atMs).capitalizedFirst, lead: BodyWords.clock(journal.days.clockMinutes(of: date(w.atMs))),
                            value: BodyWords.mass(w.kg, settings.units, journal) + (w.waistCm != nil || w.neckCm != nil || w.hipsCm != nil ? " · tape" : "")
                        ) { navigator.start(.weighIn(id: id)) }
                    }
                    if !everyOne && newest.count > Self.listed {
                        LinkRow("Earlier weigh-ins", chevron: false) { everyOne = true }
                    }
                }
            }
        }
        .task {
            guard healthDays == nil else { return }
            readHealth = await health.bodyDays(since: journal.days.start(of: journal.today.adding(days: -365 * Self.healthYears)), in: journal.healthFiles)
        }
    }

    private func latestWords(_ p: WeightPoint) -> String {
        "Last \(p.fromHealth ? "from Health" : "weighed") \(BodyWords.mass(p.kg, settings.units, journal)), \(dayWords(p.atMs))"
    }

    private func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

    private func dayWords(_ ms: Int64) -> String { dayWords(journal.days.day(containing: date(ms))) }

    private func dayWords(_ day: DayKey) -> String {
        if day == journal.today { return "today" }
        if day == journal.today.adding(days: -1) { return "yesterday" }
        return journal.dayWords(day)
    }
}

private struct FatFigure: View {
    let pct: Double
    let words: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text("~\(Int(pct.rounded()))%").type(TypeScale.displayL).accessibilityLabel("About \(Int(pct.rounded())) percent, an estimate")
            Text(words).type(TypeScale.body, .muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The weight chart: the trend as a line through every point, weigh-ins filled, Health's hollow. The trend is taken
/// over the whole history before the range is cut from it, so the first point carries what came before.
private struct WeightChart: View {
    let points: [WeightPoint]
    let trend: [Double]
    let units: MassUnits
    let range: WeightRange
    let today: DayKey
    let days: DayModel
    let zone: TimeZone
    @Environment(\.look) private var look

    private struct Shown: Identifiable {
        let id: Int
        let at: Date
        let kg: Double
        let trend: Double
        let health: Bool
    }

    private var shown: [Shown] {
        let all = points.indices.map {
            Shown(
                id: $0, at: Date(timeIntervalSince1970: Double(points[$0].atMs) / 1000), kg: value(points[$0].kg),
                trend: value(trend[$0]), health: points[$0].fromHealth)
        }
        guard range != .all else { return all }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let from = calendar.date(byAdding: .month, value: -range.rawValue, to: days.start(of: today)) ?? .distantPast
        return all.filter { $0.at >= from }
    }

    private func value(_ kg: Double) -> Double { units == .pounds ? kg / 0.45359237 : kg }

    var body: some View {
        if shown.isEmpty { Text("None in this time").type(TypeScale.body, .muted) } else { drawn(shown) }
    }

    private func drawn(_ shown: [Shown]) -> some View {
        let chart = look.chartLook
        let values = shown.flatMap { [$0.kg, $0.trend] }
        let lo = (values.min() ?? 0) - 1
        let hi = (values.max() ?? 1) + 1
        return VStack(alignment: .leading, spacing: Space.m) {
            Chart {
                ForEach(shown) { p in
                    LineMark(x: .value("When", p.at), y: .value("Trend", p.trend), series: .value("Line", "trend"))
                        .foregroundStyle(chart.line)
                        .lineStyle(StrokeStyle(lineWidth: chart.lineWidth))
                        .interpolationMethod(chart.interpolation)
                }
                ForEach(shown) { p in
                    PointMark(x: .value("When", p.at), y: .value("Weight", p.kg))
                        .symbol {
                            look.dot
                                .fill(p.health ? Color.clear : look.palette.text.color)
                                .overlay(look.dot.strokeBorder(look.palette.text.color, lineWidth: 1.5))
                                .frame(width: shown.count > 120 ? 5 : 8, height: shown.count > 120 ? 5 : 8)
                        }
                        .accessibilityLabel(p.health ? "From Health" : "Weigh-in")
                        .accessibilityValue(String(format: "%.1f", p.kg))
                }
            }
            .chartYScale(domain: lo...hi)
            .chartXScale(range: .plotDimension(padding: Space.xs))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                    AxisValueLabel(format: range == .month || range == .quarter ? .dateTime.day().month(.abbreviated) : .dateTime.month(.abbreviated).year())
                        .foregroundStyle(chart.axisInk)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                    AxisValueLabel().foregroundStyle(chart.axisInk)
                }
            }
            .frame(height: 220)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.l) { keys(chart, shown) }
                VStack(alignment: .leading, spacing: Space.xs) { keys(chart, shown) }
            }
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func keys(_ chart: ChartLook, _ shown: [Shown]) -> some View {
        key(Capsule().fill(chart.line).frame(width: 16, height: 3), "Trend")
        key(look.dot.fill(look.palette.text.color).frame(width: 8, height: 8), "Weigh-in")
        if shown.contains(where: \.health) {
            key(look.dot.strokeBorder(look.palette.text.color, lineWidth: 1.5).frame(width: 8, height: 8), "From Health")
        }
    }

    private func key(_ mark: some View, _ words: String) -> some View {
        HStack(spacing: Space.xs) {
            mark
            Text(words).type(TypeScale.bodyS, .muted).fixedSize()
        }
    }
}

enum BodyNeeds {
    /// The weigh-in Need is raised and joins the walk-through.
    static let built: Set<NeedKind> = [.weighIn]
    /// The Day page shows its "When you eat" row.
    static let whenYouEatBuilt = true
}

enum BodyWords {
    @MainActor static func mass(_ kg: Double, _ units: MassUnits, _ journal: JournalModel) -> String {
        units == .pounds
            ? "\(journal.number((kg / 0.45359237 * 10).rounded() / 10)) lb" : "\(journal.number((kg * 10).rounded() / 10)) kg"
    }

    /// "08:40", from minutes past midnight; a minute past 1440 is after midnight.
    static func clock(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// A clock time rounded to 5 minutes, as master's page shows the usual window.
    static func clock(_ minute: Double) -> String { clock(Int((minute / 5).rounded()) * 5) }

    /// "an 11 h 35", "a 12 h": eight, eleven and eighteen are said with a vowel.
    static func article(_ words: String) -> String {
        words.wholeMatch(of: /(8|11|18)\D.*/) != nil ? "An" : "A"
    }

    /// "12 h 35", "1 h", "50 min", rounded to 5; no-break spaces so it never wraps inside itself.
    static func span(_ minutes: Double) -> String {
        let m = Int((abs(minutes) / 5).rounded()) * 5
        if m < 60 { return "\(m)\u{00a0}min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h)\u{00a0}h" : "\(h)\u{00a0}h\u{00a0}\(String(format: "%02d", r))"
    }
}

/// "When you eat": the usual first and last meal, late nights counted, the weekend's shift when it is clear, and
/// each of the last four weeks as a row by its date.
struct WhenYouEatScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let clock = EatingClock.of(journal.meals.map(\.meal), today: journal.today, zone: journal.timeZone)
        Page("Food", back: { navigator.back() }) {
            Text("When you eat").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let usual = clock.usual {
                CardGroup("Usually") {
                    Text("\(BodyWords.clock(usual.first)) to \(BodyWords.clock(usual.last))").type(TypeScale.displayL)
                    Text("\(BodyWords.article(BodyWords.span(usual.window))) \(BodyWords.span(usual.window)) window").type(TypeScale.bodyL, .muted).padding(.top, Space.xxs)
                    Text(lateWords(clock)).type(TypeScale.bodyL).padding(.top, Space.l)
                    if let shift = clock.weekendShift, abs(shift) >= 5 {
                        Text("Weekends run \(BodyWords.span(Double(shift))) \(shift > 0 ? "later" : "earlier") than weekdays")
                            .type(TypeScale.bodyL).padding(.top, Space.m)
                    }
                }
            } else {
                let counted = clock.days.filter { $0.counted && $0.day != journal.today }.count
                Text("Log two meals or more on \(EatingClock.minDays) days to see it. \(counted)\u{00a0}so\u{00a0}far.")
                    .type(TypeScale.bodyL, .muted).padding(.top, Space.l)
            }
            if !clock.days.isEmpty {
                CardGroup { EatingDays(clock: clock, today: journal.today, words: { journal.dayWords($0) }) }
            }
        }
    }

    private func lateWords(_ clock: EatingClock) -> String {
        let late = clock.lateNights == 0 ? "no" : "\(clock.lateNights)"
        return clock.nights == EatingClock.usualDays
            ? "You ate after 22:00 on \(late) of the last \(clock.nights) nights"
            : "You ate after 22:00 on \(late) of the last \(clock.nights) nights you logged"
    }
}

/// One row a day for the last four weeks, newest first, each a bar from first to last meal on an axis from 05:00
/// to 05:00 with a mark per meal; the usual window behind them all, weekends shaded. A grid keeps the dates in one
/// column at any text size.
private struct EatingDays: View {
    let clock: EatingClock
    let today: DayKey
    let words: (DayKey) -> String
    @Environment(\.look) private var look

    private static let rowHeight: CGFloat = 24
    private static let axis = Double(EatingClock.dayStartsAt)...Double(EatingClock.dayStartsAt + 1440)
    private static let hours: [Double] = [360, 720, 1080, 1440]

    private func onAxis(_ minute: Double) -> Double { minute < Double(EatingClock.dayStartsAt) ? minute + 1440 : minute }

    private func label(_ day: DayKey) -> String { day == today ? "Today" : words(day) }

    private func spoken(_ d: EatingClock.Day) -> String {
        switch d.minutes.count {
        case 0: "\(label(d.day)), no meals logged"
        case 1: "\(label(d.day)), one meal, at \(BodyWords.clock(d.first))"
        default: "\(label(d.day)), \(d.minutes.count) meals, \(BodyWords.clock(d.first)) to \(BodyWords.clock(d.last))"
        }
    }

    var body: some View {
        let chart = look.chartLook
        Grid(alignment: .leading, horizontalSpacing: Space.s, verticalSpacing: 0) {
            GridRow {
                Color.clear.frame(width: 1, height: 1)
                hourLabels(chart)
            }
            ForEach(clock.days.prefix(EatingClock.usualDays), id: \.day) { d in
                GridRow {
                    Text(label(d.day)).type(chart.axis).foregroundStyle(chart.axisInk).lineLimit(1).fixedSize()
                    row(d, chart)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(d))
            }
        }
    }

    private func hourLabels(_ chart: ChartLook) -> some View {
        Text("00").type(chart.axis).hidden().frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geo in
                    ForEach(Self.hours, id: \.self) { h in
                        Text(String(format: "%02d", (Int(h) / 60) % 24)).type(chart.axis).foregroundStyle(chart.axisInk)
                            .fixedSize()
                            .position(
                                x: (h - Self.axis.lowerBound) / 1440 * geo.size.width, y: geo.size.height / 2)
                    }
                }
            }
            .padding(.bottom, Space.xxs)
            .accessibilityHidden(true)
    }

    private func row(_ d: EatingClock.Day, _ chart: ChartLook) -> some View {
        Chart {
            if let usual = clock.usual {
                RectangleMark(xStart: .value("From", onAxis(usual.first)), xEnd: .value("To", onAxis(usual.last)))
                    .foregroundStyle(chart.line.opacity(0.07))
            }
            if d.weekend {
                RectangleMark(xStart: .value("From", Self.axis.lowerBound), xEnd: .value("To", Self.axis.upperBound))
                    .foregroundStyle(look.palette.text.color.opacity(0.05))
            }
            ForEach(Self.hours, id: \.self) { h in
                RuleMark(x: .value("Hour", h)).foregroundStyle(chart.grid).lineStyle(chart.gridStroke)
            }
            if d.counted {
                RuleMark(xStart: .value("First", Double(d.first)), xEnd: .value("Last", Double(d.last)), y: .value("Row", 0.5))
                    .foregroundStyle(look.palette.text.color.opacity(0.38))
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            ForEach(Array(d.minutes.enumerated()), id: \.offset) { _, minute in
                PointMark(x: .value("Meal", Double(minute)), y: .value("Row", 0.5))
                    .symbol {
                        Capsule().fill(look.palette.text.color)
                            .frame(width: d.counted ? 2 : 5, height: d.counted ? 10 : 5)
                    }
            }
        }
        .chartXScale(domain: Self.axis)
        .chartYScale(domain: 0...1)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: Self.rowHeight)
    }
}

/// The weigh-in Need's page: a stepper on the last weight, Save, Skip this week.
struct WeighInPage: View {
    let done: () -> Void
    @Environment(\.walkThroughStep) private var step
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @State private var value: Double?
    @State private var saving = false

    private var units: MassUnits { settings.units }
    private var perKg: Double { units == .pounds ? 1 / 0.45359237 : 1 }
    private var unitWord: String { units == .pounds ? "lb" : "kg" }
    private var last: WeighIn? { journal.weighIns.map(\.weighIn).max { $0.atMs < $1.atMs } }
    private var start: Double {
        guard let kg = last?.kg else { return units == .pounds ? 160 : 75 }
        return (kg * perKg * 10).rounded() / 10
    }
    private var shown: Double { value ?? start }

    var body: some View {
        FlowPage(
            "Weigh-in", page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: done),
            primary: FlowAction("Save \(journal.number(shown)) \(unitWord)", enabled: !saving) { Task { await save() } },
            secondary: FlowAction("Skip this week") {
                if let need = journal.needs.needs.first(where: { $0.kind == .weighIn }) {
                    journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 1)))
                }
                done()
            }
        ) {
            VStack(spacing: Space.xxxl) {
                AmountStepper(
                    value: Binding(get: { shown }, set: { value = ($0 * 10).rounded() / 10 }), unit: unitWord,
                    in: (20 * perKg).rounded(.up)...(400 * perKg).rounded(.down), step: 0.1,
                    text: { journal.number($0) })
                if let last {
                    Text("Last: \(journal.weightWords(kg: last.kg, units: units)), \(lastDay(last))")
                        .type(TypeScale.body, .muted).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func lastDay(_ w: WeighIn) -> String {
        let day = journal.days.day(containing: Date(timeIntervalSince1970: Double(w.atMs) / 1000))
        if day == journal.today { return "today" }
        if day == journal.today.adding(days: -1) { return "yesterday" }
        return journal.dayWords(day)
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let receipt = await journal.run(WeightLog.self, WeightLog.Input(value: shown, unit: units))
        if receipt?.outcome == .applied { done() }
    }
}

extension JournalModel {
    /// The newest weigh-in the Navy formula can read, with the sex and height from the intake.
    func bodyFat(newestFirst: [WeighIn]) -> (pct: Double, atMs: Int64)? {
        let intake = appState.intake
        guard let sex = NavySex.of(intake), let height = FoodAnswers.of(intake, weighIns: []).heightCm else { return nil }
        for w in newestFirst {
            if let pct = WeightTrend.bodyFat(w, sex: sex, heightCm: height) { return (pct, w.atMs) }
        }
        return nil
    }
}
