import Actions
import Engine
import Kit
import Store
import SwiftUI

/// History's root: Trends for one habit. The habit, one figure, what's usual, the chart with its controls under it,
/// then rows.
struct TrendsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var restored = false

    var body: some View {
        let selection = navigator.trendsSelection(journal)
        VStack(spacing: 0) {
            PlaceHeader("History") {
                if let id = selection?.subject.id, selection?.subject.kind == .habit {
                    QuietButton("Share") { navigator.start(.report(habitID: id)) }
                }
            }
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
                            if selection.subject.measure == .count {
                                LinkRow("Compare", value: compared(selection)) { navigator.open(.trendsCompare) }
                            }
                            LinkRow("When it happens") { navigator.open(.trendsWhen) }
                            LinkRow("What set it off") { navigator.open(.trendsTriggers) }
                            if let id = selection.subject.id, selection.subject.kind == .habit, let habit = journal.habit(id) {
                                LinkRow(habit.name) { navigator.open(.habit(id: id)) }
                            }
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

    /// What else is on the chart: "Coffee, Mood".
    private func compared(_ selection: TrendsSelection) -> String? {
        let names = selection.compared.compactMap { journal.habit($0)?.name }
            + (selection.mood ? ["Mood"] : []) + (selection.weight ? ["Weight"] : [])
            + (selection.health.flatMap(TrendsHealth.init(id:)).map { [$0.name] } ?? [])
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }
}

/// Trends' body: the habit, the figure and its usual, the chart and its controls, the description. While a range
/// loads, the chart draws what the live window holds, greyed, so the controls never leave a blank.
struct TrendsBody: View {
    let data: TrendsData
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let selection = data.selection
        let book = data.book ?? data.window
        let figures = TrendsFigures.make(selection, book: book, locale: journal.locale)
        let chart = ChartFigures(selection.spec, book: book, locale: journal.locale)
        let loaded = data.book != nil
        VStack(alignment: .leading, spacing: 0) {
            HabitSwitch(selection: data.chosen).padding(.top, Space.xs)
            AdaptiveRow(spacing: Space.s) {
                Text(loaded ? figures.figure : "0").type(TypeScale.countXL)
                    .contentTransition(.numericText())
                Text(loaded ? figures.basis : " ").type(TypeScale.bodyL, .muted)
            }
            .opacity(loaded ? 1 : 0)
            .vouched(data.coverage)
            .accessibilityElement(children: .combine)
            .accessibilityHidden(!loaded)
            .padding(.top, Space.l)
            // The usual reads the four weeks before the range, which a partial read does not hold.
            if loaded, let usual = figures.usual, data.coverage.isComplete {
                Text(usual).type(TypeScale.bodyL).padding(.top, Space.xs)
            }
            CoverageLine(coverage: data.coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
            TrendsChart(
                figures: chart, spec: selection.spec, rule: rule(selection, chart), under: loaded ? data.under(book) : [],
                readout: { loaded ? TrendsFigures.readout(selection, bucket: $0, book: book, locale: journal.locale) : nil },
                open: { day in
                    navigator.open(.historyDay(day, habitID: selection.subject.kind == .habit ? selection.subject.id : nil))
                },
                heldFrom: loaded ? data.coverage.heldFrom : data.windowFrom
            )
            .vouched(data.coverage)
            .allowsHitTesting(loaded)
            .padding(.top, Space.m)
            TrendsControls(selection: data.chosen).padding(.top, Space.l)
            if loaded, let note = figures.unitNote {
                Text(note).type(TypeScale.bodyS, .muted).padding(.top, Space.m)
            }
            if loaded {
                ForEach(figures.leftOut, id: \.self) { line in
                    Text(line).type(TypeScale.bodyS, .muted).padding(.top, Space.xs)
                }
            }
            if loaded, let description = figures.description {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("Description, not a finding").type(TypeScale.bodyS, .muted)
                    Text(description).type(TypeScale.bodyL)
                }
                .padding(.top, Space.xl)
            }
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

    /// On the range control: "90 days".
    static func short(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days30: "30 days"
        case .days90: "90 days"
        case .year: "Year"
        case .all: "All"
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

/// What Trends' pages draw from: the selection's range as read, and its coverage. `book` is nil while it loads;
/// `window` is the live window's book meanwhile, which holds the range only from `windowFrom`. Just after a tap,
/// `selection` is the one the figures were read for and `chosen` the one the controls show.
struct TrendsData {
    let selection: TrendsSelection
    let chosen: TrendsSelection
    let coverage: Coverage
    let book: FigureBook?
    let window: FigureBook
    let windowFrom: DayKey
    /// The Health measure's daily values, when one is picked.
    let health: [DayValue]

    init(
        selection: TrendsSelection, chosen: TrendsSelection? = nil, coverage: Coverage, book: FigureBook?,
        window: FigureBook, windowFrom: DayKey, health: [DayValue]
    ) {
        self.selection = selection
        self.chosen = chosen ?? selection
        self.coverage = coverage
        self.book = book
        self.window = window
        self.windowFrom = windowFrom
        self.health = health
    }

    /// The Health measure per bucket of the selection's chart; empty when none is picked or it has no values.
    func under(_ book: FigureBook) -> [Double?] {
        guard !health.isEmpty, selection.view == .line, selection.subject.measure == .count else { return [] }
        let spec = selection.spec
        let range = book.range(
            spec.rangeDays(today: book.today), spec.series + (spec.compare.map { [$0] } ?? []), bucket: spec.bucket)
        return book.levelMeans(range, health)
    }
}

/// Reads the selection's range and hands its pages `TrendsData`. Reads stay held while nothing changes in the
/// journal, so going back to a range draws it at once. After a tap the last chart stays up to `patience` while the
/// new read is made, so a quick read swaps one chart for the other without a loading flash; a slower one reads as
/// loading until it lands. After a new entry the last chart stays until the new read lands.
struct TrendsReading<Content: View>: View {
    let selection: TrendsSelection
    @ViewBuilder let content: (TrendsData) -> Content
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @Environment(\.look) private var look
    @State private var held: [Key: Held] = [:]
    /// The last key drawn from its own read.
    @State private var drawn: Key?
    /// The key whose patience ran out before its read landed.
    @State private var waited: Key?

    private static var patience: Duration { .milliseconds(300) }

    private struct Held {
        let read: RangeRead
        let health: [DayValue]
    }

    private struct Key: Hashable {
        let selection: TrendsSelection
        let units: MassUnits
        let entries: Int
        let last: String?
        let whole: Int

        func sameJournal(_ other: Key) -> Bool { entries == other.entries && last == other.last && whole == other.whole }
    }

    var body: some View {
        let units = settings?.units ?? .kilograms
        let key = Key(
            selection: selection, units: units, entries: journal.entries.count, last: journal.entries.last?.id,
            whole: journal.wholeRevision)
        let (shownKey, shown) = showing(key)
        content(
            TrendsData(
                selection: shownKey.selection, chosen: selection, coverage: shown?.read.coverage ?? .loading,
                book: shown.map { journal.figureBook(history: $0.read.history, units: units) },
                window: journal.figureBook(units: units),
                windowFrom: journal.today.adding(days: -JournalModel.windowDays),
                health: shown?.health ?? [])
        )
        .task(id: key) {
            guard held[key] == nil else {
                drawn = key
                return
            }
            let read = await journal.rangeRead(selection.spec, units: units)
            let health = selection.health.flatMap(TrendsHealth.init(id:))?.days(journal.healthFiles) ?? []
            guard !Task.isCancelled else { return }
            // Reads for an older state of the journal can never be shown again.
            var next = held.filter { $0.key.sameJournal(key) }
            next[key] = Held(read: read, health: health)
            // The first read lands as the page opens; a later one replaces a chart already drawn, so it eases in.
            if drawn == nil {
                held = next
            } else {
                withAnimation(look.change()) { held = next }
            }
            drawn = key
        }
        .task(id: key) {
            try? await Task.sleep(for: Self.patience)
            guard !Task.isCancelled, held[key] == nil else { return }
            withAnimation(look.change()) { waited = key }
        }
    }

    /// What to draw for `key`: its own read; else the same selection's read for the journal before a new entry;
    /// else, within patience, the chart last drawn; else nothing, which reads as loading.
    private func showing(_ key: Key) -> (Key, Held?) {
        if let own = held[key] { return (key, own) }
        if let before = held.first(where: { $0.key.selection == key.selection && $0.key.units == key.units }) {
            return (before.key, before.value)
        }
        if waited != key, let drawn, let last = held[drawn] { return (drawn, last) }
        return (key, nil)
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
