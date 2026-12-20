import Actions
import Engine
import Kit
import Store
import SwiftUI

/// History's root: Trends for one habit. One figure, what's usual, one chart, one description, then rows.
struct TrendsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var restored = false

    var body: some View {
        let selection = navigator.trendsSelection(journal)
        VStack(spacing: 0) {
            HStack {
                Text(selection.map { TrendsWords.range($0.range) } ?? "History").type(TypeScale.label, .muted)
                Spacer()
                if let id = selection?.subject.id, selection?.subject.kind == .habit {
                    QuietButton("Share") { navigator.start(.report(habitID: id)) }
                }
            }
            .frame(minHeight: Sizes.hitTarget)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.xs)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let selection {
                        TrendsReading(selection: selection) { data in TrendsBody(data: data) }
                    } else {
                        Text("Nothing to chart yet").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                            .padding(.top, Space.l)
                        QuietButton("Add a habit", ink: .text) { navigator.start(.habitNew) }
                            .padding(.top, Space.m)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        if let selection {
                            if let id = selection.subject.id, selection.subject.kind == .habit, let habit = journal.habit(id) {
                                LinkRow(habit.name) { navigator.open(.habit(id: id)) }
                            }
                            LinkRow("Ranges and views") { navigator.open(.trendsViews) }
                        }
                        LinkRow("Patterns") { navigator.open(.patterns(habitID: nil)) }
                        LinkRow("Journal") { navigator.open(.journal) }
                        LinkRow("Mood") { navigator.open(.moodHistory) }
                        LinkRow("Look back") { navigator.open(.lookBack) }
                        if !journal.activeHabits.isEmpty {
                            LinkRow("Make a report") {
                                navigator.start(.report(habitID: selection?.subject.kind == .habit ? selection?.subject.id : nil))
                            }
                        }
                        LinkRow("Export my data") { navigator.start(.export) }
                    }
                    .padding(.top, Space.xxl)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.m)
            }
        }
        // Habits arrive after launch, so the kept selection is tried again until one holds or something chose.
        .task(id: journal.activeHabits.count) {
            guard !restored else { return }
            if let chosen = navigator.trends {
                TrendsMemory.keep(chosen, journal)
                restored = true
            } else if let kept = TrendsMemory.restore(journal) {
                navigator.trends = kept
                restored = true
            }
        }
        .onChange(of: navigator.trends) { _, chosen in
            guard let chosen else { return }
            restored = true
            TrendsMemory.keep(chosen, journal)
        }
    }
}

/// The five things on Trends: the switch, the figure and its usual, the chart, the description.
private struct TrendsBody: View {
    let data: TrendsData
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let selection = data.selection
        HabitSwitch(selection: selection)
        if let book = data.book {
            let figures = TrendsFigures.make(selection, book: book, locale: journal.locale)
            let chart = ChartFigures(selection.spec, book: book, locale: journal.locale)
            AdaptiveRow(spacing: Space.s) {
                Text(figures.figure).type(TypeScale.countXL)
                Text(figures.basis).type(TypeScale.bodyL, .muted)
            }
            .vouched(data.coverage)
            .accessibilityElement(children: .combine)
            .padding(.top, Space.xl)
            // The usual reads the four weeks before the range, which a partial read does not hold.
            if let usual = figures.usual, data.coverage.isComplete {
                Text(usual).type(TypeScale.bodyL).vouched(data.coverage).padding(.top, Space.xs)
            }
            CoverageLine(coverage: data.coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
            TrendsChart(
                figures: chart, spec: selection.spec, rule: rule(selection, chart), under: data.under(book),
                readout: { TrendsFigures.readout(selection, bucket: $0, book: book, locale: journal.locale) },
                open: { day in
                    navigator.open(.historyDay(day, habitID: selection.subject.kind == .habit ? selection.subject.id : nil))
                },
                heldFrom: data.coverage.heldFrom
            )
            .vouched(data.coverage)
            .padding(.top, Space.l)
            if let note = figures.unitNote {
                Text(note).type(TypeScale.bodyS, .muted).padding(.top, Space.s)
            }
            ForEach(figures.leftOut, id: \.self) { line in
                Text(line).type(TypeScale.bodyS, .muted).padding(.top, Space.xxs)
            }
            if let description = figures.description {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("Description, not a finding").type(TypeScale.bodyS, .muted)
                    Text(description).type(TypeScale.bodyL)
                }
                .padding(.top, Space.xl)
            }
        } else {
            Text("0").type(TypeScale.countXL).hidden().padding(.top, Space.xl).accessibilityHidden(true)
            CoverageLine(coverage: .loading, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
            ChartFrame().padding(.top, Space.l)
        }
    }

    /// The habit's own line in one bucket's terms; only on a habit's count, where it was set.
    private func rule(_ selection: TrendsSelection, _ chart: ChartFigures) -> Double? {
        guard selection.view == .line, selection.subject.kind == .habit, selection.subject.measure == .count,
            let id = selection.subject.id, let line = journal.habit(id)?.line
        else { return nil }
        let step = Double(chart.stepDays)
        return line.period == .day ? line.amount * step : line.amount * step / 7
    }
}

/// The chart's empty frame while its range loads: the gridlines alone, at the chart's height, so nothing moves when
/// the marks arrive.
struct ChartFrame: View {
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { i in
                if i > 0 { Spacer(minLength: 0) }
                Rectangle().fill(look.chartLook.grid).frame(height: 1)
            }
        }
        .frame(height: 200)
        .padding(.top, Space.xs + 24)
        .accessibilityHidden(true)
    }
}

/// The habit Trends draws: the three most logged, and "More" past three. A group on show leads the row.
struct HabitSwitch: View {
    let selection: TrendsSelection
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let habits = TrendsWords.mostLogged(journal)
        let group = selection.subject.kind == .category ? selection.subject.id : nil
        let shown = shown(habits, room: group == nil ? 3 : 2)
        AdaptiveRow(spacing: Space.l) {
            if let group {
                Text(TrendsWords.group(group)).type(TypeScale.displayM).frame(minHeight: Sizes.hitTarget)
                    .accessibilityAddTraits(.isSelected)
            }
            ForEach(shown, id: \.id) { habit in
                let here = selection.subject.kind == .habit && selection.subject.id == habit.id
                Button {
                    var next = selection
                    next.subject = ChartSpec.Series(.habit, id: habit.id)
                    next.compared.removeAll { $0 == habit.id }
                    navigator.trends = next
                } label: {
                    Text(habit.name).type(TypeScale.displayM, here ? .text : .muted)
                        .frame(minHeight: Sizes.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(here ? .isSelected : [])
            }
            if habits.count > shown.count {
                QuietButton("More") { navigator.open(.trendsViews) }
            }
        }
        .padding(.top, Space.s)
    }

    /// The first `room` habits, the one on show taking the last place when it is not among them.
    private func shown(_ habits: [Habit], room: Int) -> [Habit] {
        var shown = Array(habits.prefix(room))
        if selection.subject.kind == .habit, let id = selection.subject.id, !shown.isEmpty,
            !shown.contains(where: { $0.id == id }), let picked = habits.first(where: { $0.id == id })
        {
            shown[shown.count - 1] = picked
        }
        return shown
    }
}

/// The words Trends' pages share.
enum TrendsWords {
    static func range(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days30: "Last 30 days"
        case .days90: "Last 90 days"
        case .year: "Last year"
        case .all: "All time"
        }
    }

    /// After "Loading" and "in": "the year".
    static func loading(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days30: "the last 30 days"
        case .days90: "the last 90 days"
        case .year: "the year"
        case .all: "all of it"
        }
    }

    /// "All alcohol".
    static func group(_ category: String) -> String { "All \(category)" }

    static func measure(_ measure: ChartSpec.Series.Measure) -> String {
        switch measure {
        case .count: "Count"
        case .spend: "Spend"
        case .units: "Units"
        }
    }

    /// Active habits, most entries in the live window first; ties keep creation order.
    @MainActor static func mostLogged(_ journal: JournalModel) -> [Habit] {
        var counts: [String: Int] = [:]
        for entry in journal.entries { counts[entry.viceID, default: 0] += 1 }
        return journal.activeHabits.enumerated()
            .sorted { a, b in
                let (x, y) = (counts[a.element.id] ?? 0, counts[b.element.id] ?? 0)
                return x != y ? x > y : a.offset < b.offset
            }
            .map(\.element)
    }
}

/// What Trends' pages draw from: the selection's range as read, and its coverage. `book` is nil while it loads.
struct TrendsData {
    let selection: TrendsSelection
    let coverage: Coverage
    let book: FigureBook?
    /// The Health measure's daily values, when one is picked.
    let health: [DayValue]

    /// The Health measure per bucket of the selection's chart; empty when none is picked or it has no values.
    func under(_ book: FigureBook) -> [Double?] {
        guard !health.isEmpty, selection.view == .line, selection.subject.measure == .count else { return [] }
        let spec = selection.spec
        let range = book.range(
            spec.rangeDays(today: book.today), spec.series + (spec.compare.map { [$0] } ?? []), bucket: spec.bucket)
        return book.levelMeans(range, health)
    }
}

/// Reads the selection's range and hands its pages `TrendsData`. A read made for another selection is never shown
/// for this one: it reads as loading until its own arrives.
struct TrendsReading<Content: View>: View {
    let selection: TrendsSelection
    @ViewBuilder let content: (TrendsData) -> Content
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @State private var held: Held?

    private struct Held {
        let selection: TrendsSelection
        let units: MassUnits
        let read: RangeRead
        let health: [DayValue]
    }

    private struct Key: Equatable {
        let selection: TrendsSelection
        let units: MassUnits
        let entries: Int
        let last: String?
        let whole: Int
    }

    var body: some View {
        let units = settings?.units ?? .kilograms
        let current = held.flatMap { $0.selection == selection && $0.units == units ? $0 : nil }
        content(
            TrendsData(
                selection: selection, coverage: current?.read.coverage ?? .loading,
                book: current.map { journal.figureBook(history: $0.read.history, units: units) },
                health: current?.health ?? [])
        )
        .task(
            id: Key(
                selection: selection, units: units, entries: journal.entries.count, last: journal.entries.last?.id,
                whole: journal.wholeRevision)
        ) {
            let read = await journal.rangeRead(selection.spec, units: units)
            let health = selection.health.flatMap(TrendsHealth.init(id:))?.days(journal.healthFiles) ?? []
            if !Task.isCancelled { held = Held(selection: selection, units: units, read: read, health: health) }
        }
    }
}

/// The Health measures Trends can draw under the line, by the Health seam's metric ids.
enum TrendsHealth: String, CaseIterable {
    case sleep = "sleepAsleep"
    case steps = "stepCount"
    case restingHeart = "restingHeartRate"

    init?(id: String) { self.init(rawValue: id) }

    var name: String {
        switch self {
        case .sleep: "Sleep"
        case .steps: "Steps"
        case .restingHeart: "Resting heart rate"
        }
    }

    var topic: HealthTopic {
        switch self {
        case .sleep: .sleep
        case .steps: .activity
        case .restingHeart: .heart
        }
    }

    /// Each day's value from the sealed daily file, sleep in hours.
    func days(_ files: HealthFiles) -> [DayValue] {
        guard let daily = files.daily?.read(HealthDaily.self) else { return [] }
        return daily.days.compactMap { key, row in
            guard let day = DayKey(parsing: key), let value = row[rawValue] else { return nil }
            return DayValue(day: day, value: self == .sleep ? value / 60 : value)
        }
        .sorted { $0.day < $1.day }
    }
}
