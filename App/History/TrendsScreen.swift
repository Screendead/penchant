import Actions
import Engine
import Kit
import Store
import SwiftUI

/// History's root: one habit's figure, its chart with the controls under it, then a small drawn tile for each thing
/// behind it.
struct TrendsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var restored = false

    var body: some View {
        let selection = navigator.trendsSelection(journal)
        VStack(spacing: 0) {
            PlaceHeader("History") {
                if !journal.habits.isEmpty {
                    QuietButton("Report") {
                        navigator.start(.report(habitID: selection?.subject.kind == .habit ? selection?.subject.id : nil))
                    }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let selection {
                        TrendsReading(selection: selection) { data in
                            TrendsBody(data: data)
                            HistoryTiles(drawing: data.drawn, subject: data.selection.subject).padding(.top, Space.m)
                        }
                    } else {
                        EmptyPlace("Nothing to chart yet", art: .chart, action: ("Add a habit", { navigator.start(.habitNew) }))
                        if !journal.habits.isEmpty { HistoryTiles(drawing: nil, subject: nil).padding(.top, Space.xl) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.m)
            }
        }
        // Habits arrive after launch, so the kept selection is tried again until one holds or something chose.
        .task(id: journal.habits.count) {
            guard !restored else { return }
            if let chosen = navigator.trends {
                TrendsMemory.keep(chosen, journal)
                restored = true
            } else if let kept = TrendsMemory.restore(journal) {
                navigator.trends = kept
                restored = true
            } else if !journal.entries.isEmpty, let most = TrendsWords.mostLogged(journal).first {
                navigator.trends = TrendsSelection(habit: most.id)
            }
        }
        .onChange(of: navigator.trends) { _, chosen in
            guard let chosen else { return }
            restored = true
            TrendsMemory.keep(chosen, journal)
        }
    }
}

/// Trends' body: the habit, the figure and its usual, the chart and its controls, the description. While a range
/// loads, the chart draws what the live window holds, greyed, so the controls never leave a blank.
struct TrendsBody: View {
    let data: TrendsData
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    /// Every urge, the ones from before the live window too; nil until read.
    @State private var allUrges: [Urge]?

    /// The charted habit's urges in each bucket of the chart; they never join its totals.
    private func urges(_ selection: TrendsSelection, _ chart: ChartFigures) -> [Int] {
        guard selection.subject.kind == .habit else { return [] }
        let days = (allUrges ?? journal.urges).filter { $0.viceID == selection.subject.id }.map { journal.days.lateDay(of: $0.createdAt.date) }
        guard !days.isEmpty else { return [] }
        return chart.starts.indices.map { i in
            let from = chart.starts[i], to = chart.starts.indices.contains(i + 1) ? chart.starts[i + 1] : journal.today.adding(days: 1)
            return days.filter { $0 >= from && $0 < to }.count
        }
    }

    var body: some View {
        let selection = data.selection
        let drawing = data.drawn ?? data.windowDrawn
        let figures = drawing.figures
        let loaded = data.drawn != nil
        VStack(alignment: .leading, spacing: 0) {
            HabitSwitch(selection: data.chosen)
            Pane {
                VStack(alignment: .leading, spacing: 0) {
                    Group {
                        if let stats = drawing.stats {
                            TrendsStatsView(
                                stats: stats, line: line(selection),
                                // The usual reads the four weeks before the range, which a partial read does not hold.
                                usual: data.coverage.isComplete && (selection.subject.kind == .category || selection.subject.measure == .count)
                                    ? figures.usualPerDay : nil,
                                stepDays: drawing.chart.stepDays)
                        }
                    }
                    .opacity(loaded ? 1 : 0)
                    .vouched(data.coverage)
                    .accessibilityHidden(!loaded)
                    CoverageLine(coverage: data.coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
                    TrendsChart(
                        figures: drawing.chart, spec: selection.spec, rule: rule(selection, drawing.chart), under: loaded ? data.under : [],
                        urges: loaded ? urges(selection, drawing.chart) : [],
                        readout: { loaded ? readout($0, drawing, data.under) : nil },
                        open: { day in
                            navigator.open(.historyDay(day, habitID: selection.subject.kind == .habit ? selection.subject.id : nil))
                        },
                        heldFrom: loaded ? data.coverage.heldFrom : data.windowFrom
                    )
                    .vouched(data.coverage)
                    .allowsHitTesting(loaded)
                    .padding(.top, Space.m)
                    if loaded, let kept = line(selection), let stats = drawing.stats, !stats.matches(kept) {
                        Text("Your line, \(Comparison.number(kept.amount)) a \(kept.period == .day ? "day" : "week"), shows on the \(kept.period == .day ? "daily" : "weekly") bars.")
                            .type(TypeScale.bodyS, .muted).padding(.top, Space.xs)
                    }
                    if selection.view == .line, !drawing.chart.empty {
                        AverageStepper(selection: data.chosen, chart: drawing.chart).padding(.top, Space.xs)
                    }
                }
            }
            .padding(.top, Space.m)
            TrendsControls(selection: data.chosen).padding(.top, Space.m)
            CompareChips(selection: data.chosen).padding(.top, Space.xxs)
            if loaded, let n = drawing.stats?.withoutStrength, n > 0 {
                Text(TrendsWords.withoutStrength(n)).type(TypeScale.bodyS, .muted).padding(.top, Space.m)
            }
            if loaded, let note = figures.unitNote {
                Text(note).type(TypeScale.bodyS, .muted).padding(.top, Space.m)
            }
            if loaded {
                ForEach(figures.leftOut, id: \.self) { line in
                    Text(line).type(TypeScale.bodyS, .muted).padding(.top, Space.xs)
                }
            }
        }
        .task(id: [journal.wholeRevision, journal.urges.count]) { allUrges = await journal.allRecords(.urges).compactMap(\.urge) }
    }

    /// The bucket's own words, with the Health measure and the habits drawn with it under them.
    private func readout(_ i: Int, _ drawing: TrendsDrawing, _ under: [Double?]) -> BucketReadout? {
        guard let read = drawing.readout(i) else { return nil }
        var also = [read.late].compactMap { $0 }
        for series in drawing.chart.series.dropFirst() where series.habitID != nil && series.values.indices.contains(i) {
            if let habit = series.habitID.flatMap(journal.habit) { also.append("\(habit.name) \(journal.amountWords(series.values[i], of: habit))") }
        }
        if let measure = drawing.selection.health.flatMap(TrendsHealth.init(rawValue:)), under.indices.contains(i) {
            also.append("\(measure.name) \(under[i].map(measure.words) ?? "none")")
        }
        return BucketReadout(when: read.when, amount: read.amount, day: read.day, late: also.isEmpty ? nil : also.joined(separator: ", "))
    }

    /// The habit's own line, over the bars of its own period.
    private func rule(_ selection: TrendsSelection, _ chart: ChartFigures) -> Double? {
        guard selection.view == .line, selection.subject.measure == .count, let line = line(selection),
            (line.period == .day) == (chart.stepDays == 1)
        else { return nil }
        return line.amount
    }

    private func line(_ selection: TrendsSelection) -> HabitLine? {
        selection.subject.kind == .habit ? selection.subject.id.flatMap(journal.habit)?.line : nil
    }
}

/// The words Trends' pages share.
enum TrendsWords {
    static func range(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days7: "Last 7 days"
        case .days30: "Last 30 days"
        case .days90: "Last 90 days"
        case .year: "Last year"
        case .all: "All time"
        }
    }

    static func withoutStrength(_ n: Int) -> String {
        "\(n) \(n == 1 ? "entry" : "entries") had no strength, so \(n == 1 ? "it counts" : "they count") nothing here. "
            + "Set a usual strength on the habit, or one on the entry."
    }

    /// On the range control: "90D".
    static func short(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days7: "7D"
        case .days30: "30D"
        case .days90: "90D"
        case .year: "1Y"
        case .all: "All"
        }
    }

    /// After "Loading" and "in": "the year".
    static func loading(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days7: "the last 7 days"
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

/// What Trends' pages draw from: the selection's range as read, and its coverage. `drawn` is nil while it loads;
/// `windowDrawn` is the live window's meanwhile, which holds the range only from `windowFrom`. Just after a tap,
/// `selection` is the one the figures were read for and `chosen` the one the controls show.
struct TrendsData {
    let selection: TrendsSelection
    let chosen: TrendsSelection
    let coverage: Coverage
    let drawn: TrendsDrawing?
    let windowDrawn: TrendsDrawing
    let windowFrom: DayKey
    /// The Health measure per bucket of the selection's chart; empty when none is picked or it has no values.
    let under: [Double?]

    init(
        selection: TrendsSelection, chosen: TrendsSelection? = nil, coverage: Coverage, drawn: TrendsDrawing?,
        windowDrawn: TrendsDrawing, windowFrom: DayKey, under: [Double?] = []
    ) {
        self.selection = selection
        self.chosen = chosen ?? selection
        self.coverage = coverage
        self.drawn = drawn
        self.windowDrawn = windowDrawn
        self.windowFrom = windowFrom
        self.under = under
    }

    static func under(_ selection: TrendsSelection, _ health: [DayValue], book: FigureBook) -> [Double?] {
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
    @State private var window = WindowDrawing()

    private static var patience: Duration { .milliseconds(300) }

    private struct Held {
        let coverage: Coverage
        let drawing: TrendsDrawing
        let under: [Double?]
    }

    private struct Key: Hashable {
        let selection: TrendsSelection
        let units: MassUnits
        /// The place stays alive past midnight.
        let today: DayKey
        let entries: Int
        let last: String?
        let whole: Int

        func sameJournal(_ other: Key) -> Bool { entries == other.entries && last == other.last && whole == other.whole }
    }

    var body: some View {
        WhileShown { key } content: { reading($0) }
    }

    private var key: Key {
        Key(
            selection: selection, units: settings?.units ?? .kilograms, today: journal.today, entries: journal.entries.count,
            last: journal.entries.last?.id, whole: journal.wholeRevision)
    }

    private func reading(_ key: Key) -> some View {
        let units = key.units
        let (shownKey, shown) = showing(key)
        return content(
            TrendsData(
                selection: shownKey.selection, chosen: key.selection, coverage: shown?.coverage ?? .loading, drawn: shown?.drawing,
                windowDrawn: shown?.drawing
                    ?? window.of(shownKey.selection, book: journal.figureBook(units: units), locale: journal.locale),
                windowFrom: journal.today.adding(days: -JournalModel.windowDays), under: shown?.under ?? [])
        )
        .task(id: key) {
            guard held[key] == nil else {
                drawn = key
                return
            }
            let read = await journal.rangeRead(key.selection.spec, units: units)
            let health = key.selection.health.flatMap(TrendsHealth.init(rawValue:))?.days(journal.healthFiles) ?? []
            guard !Task.isCancelled else { return }
            let selection = key.selection, locale = journal.locale, today = key.today, days = journal.days
            let habits = journal.habits, figureHabits = journal.derived.figureHabits.value, history = read.history
            // The book too is made off the main thread: it places every entry of the range on its day.
            let made = await Task.detached(priority: .userInitiated) {
                let book = FigureBook(
                    days: JournalDays(
                        dayModel: days, habits: habits.map(HabitInfo.init(habit:)), uses: history.entries.map(HabitUse.init(entry:)),
                        counting: .evening),
                    habits: figureHabits, today: today, moods: history.moods, weights: history.weights)
                return (TrendsDrawing.make(selection, book: book, locale: locale), TrendsData.under(selection, health, book: book))
            }.value
            guard !Task.isCancelled else { return }
            // Reads for an older state of the journal can never be shown again.
            var next = held.filter { $0.key.sameJournal(key) }
            next[key] = Held(coverage: read.coverage, drawing: made.0, under: made.1)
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
