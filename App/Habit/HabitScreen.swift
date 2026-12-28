import Actions
import Engine
import Kit
import Store
import SwiftUI

/// A habit's page: the day's count and +1, what's usual and the week, the last 30 days, its findings, then its last
/// few entries, each opening to change. Everything that changes the habit itself is behind Edit.
struct HabitScreen: View {
    let habitID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @Environment(\.look) private var look
    /// The last 30 days and the four weeks before, which the usual figure reads; kept while a re-read runs.
    @State private var read: RangeRead?

    init(habitID: String) { self.habitID = habitID }

    private struct ReadKey: Equatable {
        let habitID: String
        let entries: Int
        let last: String?
        let whole: Int
    }

    var body: some View {
        Page(
            "Habit", back: { navigator.back() },
            trailing: {
                if let habit = journal.habit(habitID), !habit.locked {
                    QuietButton("Edit") { navigator.start(.habitEdit(id: habitID)) }.accessibilityLabel("Edit this habit")
                }
            }
        ) {
            if let habit = journal.habit(habitID) {
                content(habit)
            } else {
                Text("That habit isn't there any more.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            }
        }
        .task(
            id: ReadKey(
                habitID: habitID, entries: journal.entries.count, last: journal.entries.last?.id,
                whole: journal.wholeRevision)
        ) {
            let fresh = await journal.rangeRead(TrendsSelection(habit: habitID).spec, units: units)
            if !Task.isCancelled { read = fresh }
        }
    }

    private var units: MassUnits { settings?.units ?? .kilograms }

    @ViewBuilder private func content(_ habit: Habit) -> some View {
        let day = journal.day
        let count = journal.count(of: habit.id, on: day)
        let selection = TrendsSelection(habit: habit.id)
        let coverage = read?.coverage ?? .loading
        let book = journal.figureBook(history: read?.history, units: units)

        HStack(spacing: Space.s) {
            HabitDot(slot: journal.slot(of: habit.id))
            Text(habit.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        }

        let facts = [
            coverage.heldFrom == nil ? TrendsFigures.make(selection, book: book, locale: journal.locale).usual?
                .trimmingCharacters(in: ["."]) : nil,
            weekWords(habit, on: day, book: book, coverage: coverage),
            urgeWords(habit, on: day),
            habit.line.flatMap { line in journal.lineTotal(habit, on: day).map { journal.lineWords(line, total: $0) } },
        ].compactMap { $0 }
        Pane {
            VStack(alignment: .leading, spacing: 0) {
                AdaptiveRow(spacing: Space.m) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(journal.number(count))
                            .type(TypeScale.countXL)
                            .contentTransition(.numericText())
                        Text(countWords(count, of: habit, on: day)).type(TypeScale.bodyL, .muted)
                    }
                    .accessibilityElement(children: .combine)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !habit.archived && !habit.locked {
                        QuietButton("Log an urge") { navigator.start(.urge(habitID: habit.id)) }
                        TapOrHold {
                            Task { await navigator.askMoodInPassing(after: await journal.logOne(habit), of: habit.id, in: journal, settings: settings) }
                        } hold: {
                            navigator.start(.logHabit(id: habit.id, day: journal.day))
                        } label: { act in
                            RoundButton("+1", says: "Log one \(habit.name)", diameter: 64, action: act)
                        }
                    }
                }
                .changes(on: count, Curves.enter, milliseconds: Durations.tallyRoll)
                if !facts.isEmpty {
                    WordFlow(spacing: Space.xs) { ForEach(facts, id: \.self) { Chip($0) } }
                        .vouched(coverage)
                        .padding(.top, Space.l)
                }
            }
        }
        .padding(.top, Space.xl)

        lastThirtyDays(selection, book: book, coverage: coverage).padding(.top, Space.s)

        HabitPatterns(habitID: habit.id)

        recent(habit)

        if habit.strength != nil {
            RowGroup { LinkRow("What's still in you") { navigator.open(.stillInYou) } }
        }
    }

    /// The last few entries of the live window, newest first, then all of them.
    private func recent(_ habit: Habit) -> some View {
        let last = journal.entries.reversed().lazy.filter { $0.viceID == habit.id }.prefix(Self.recentEntries)
        return RowGroup {
            ForEach(Array(last), id: \.id) { entry in
                let day = journal.days.day(containing: entry.createdAt.date)
                let amount = journal.amountWords(journal.amount(of: entry), of: habit)
                let food = journal.food(of: entry.id)?.item.name
                LinkRow(
                    food.map { FoodMatcher.same($0, habit.name) ? amount : "\(amount), \($0)" } ?? amount, detail: journal.saidWords(entry),
                    lead: journal.timeWords(entry.createdAt.date),
                    value: day == journal.today ? "Today" : journal.dayWords(day)
                ) { navigator.start(.entryEdit(id: entry.id)) }
            }
            LinkRow("Every entry") { navigator.open(.habitEntries(id: habit.id)) }
        }
    }

    private static let recentEntries = 4

    /// The small chart: a tap opens Trends on this habit.
    private func lastThirtyDays(_ selection: TrendsSelection, book: FigureBook, coverage: Coverage) -> some View {
        let figures = ChartFigures(selection.spec, book: book, locale: journal.locale)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                navigator.showTrends(selection)
            } label: {
                VStack(alignment: .leading, spacing: Space.m) {
                    HStack(spacing: Space.s) {
                        Text("The last 30 days").type(TypeScale.cardRow)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(look.palette.muted.color)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Sizes.hitTarget)
                    // The chart's own gestures would take the tap meant for Trends.
                    ChartMarks(figures: figures, spec: selection.spec, heldFrom: coverage.heldFrom)
                        .allowsHitTesting(false)
                        .vouched(coverage)
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
                .card(.pane)
            }
            .buttonStyle(SkinPress(.card))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The last 30 days")
            .accessibilityValue(coverage.isComplete ? figures.summary : "")
            .accessibilityAddTraits(.isButton)
            CoverageLine(coverage: coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
        }
    }

    /// "glasses today", "glass on Wed 9 Dec".
    private func countWords(_ count: Double, of habit: Habit, on day: DayKey) -> String {
        let unit = journal.unitWord(count, of: habit)
        return day == journal.today ? "\(unit) today" : "\(unit) on \(journal.dayWords(day))"
    }

    /// The days of `day`'s week up to today, Monday first.
    private func week(of day: DayKey) -> ClosedRange<DayKey> {
        day.monday...min(day.monday.adding(days: 6), journal.today)
    }

    /// "this week", or "that week" for a past day's.
    private func weekName(_ day: DayKey) -> String {
        day.monday == journal.today.monday ? "this week" : "that week"
    }

    /// "6 glasses this week", counted in evenings as Trends counts them; nil while it repeats the day's count or the
    /// range is still loading.
    private func weekWords(_ habit: Habit, on day: DayKey, book: FigureBook, coverage: Coverage) -> String? {
        guard coverage != .loading else { return nil }
        let days = week(of: day)
        let total = book.days.total(habit.id, from: days.lowerBound, through: days.upperBound)
        guard total > journal.count(of: habit.id, on: day) else { return nil }
        return "\(journal.amountWords(total, of: habit)) \(weekName(day))"
    }

    /// "3 urges this week, 2 passed". Urges never join the habit's totals.
    private func urgeWords(_ habit: Habit, on day: DayKey) -> String? {
        let days = week(of: day)
        let urges = journal.urges.filter {
            $0.viceID == habit.id && days.contains(journal.days.day(containing: $0.createdAt.date))
        }
        guard !urges.isEmpty else { return nil }
        let passed = urges.filter { $0.content.outcome == .passed }.count
        let said = "\(urges.count) \(urges.count == 1 ? "urge" : "urges") \(weekName(day))"
        return passed == 0 ? said : "\(said), \(passed) passed"
    }
}

extension Habit {
    /// "glass": one of what it is counted in; nil where that is no thing, such as a time or an hour.
    var oneWord: String? { Self.oneWord(unit: unit, plural: unitLabel, singular: unitSingular) }

    static func oneWord(unit: HabitUnit, plural: String?, singular: String?) -> String? {
        plural == nil ? (unit == .drink ? "drink" : nil) : singular
    }

    /// "sweets" for Sweets and "vapes" for Vape: the units of a habit that is counted in itself.
    var countedAs: String? {
        let name = name.lowercased(), units = (unitLabel ?? unit.rawValue + "s").lowercased()
        return [units, (unitSingular ?? "").lowercased()].contains { $0 == name || $0 == name + "s" } ? units : nil
    }
}

extension JournalModel {
    /// "glasses", "glass": the habit's unit word for `count`, as `amountWords` says it.
    func unitWord(_ count: Double, of habit: Habit) -> String {
        String(amountWords(count, of: habit).dropFirst(number(count).count + 1))
    }
}
