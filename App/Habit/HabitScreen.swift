import Actions
import Engine
import Kit
import Store
import SwiftUI

/// A habit's page: the day's count and +1, what's usual, the week, the last 30 days, and everything else about the
/// habit one row in.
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
        Page("Habit", back: { navigator.back() }) {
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
        .padding(.top, Space.l)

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
                RoundButton("+1", says: "Log one \(habit.name)", diameter: 64) {
                    Task { await journal.logOne(habit) }
                }
            }
        }
        .changes(on: count, Curves.enter, milliseconds: Durations.tallyRoll)
        .padding(.top, Space.xxxl)

        let lines = [
            coverage.heldFrom == nil ? TrendsFigures.make(selection, book: book, locale: journal.locale).usual : nil,
            weekWords(habit, on: day, book: book, coverage: coverage),
            urgeWords(habit, on: day),
        ].compactMap { $0 }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: Space.xs) {
                ForEach(lines, id: \.self) { Text($0).type(TypeScale.bodyL) }
            }
            .vouched(coverage)
            .padding(.top, Space.xl)
        }

        lastThirtyDays(selection, book: book, coverage: coverage).padding(.top, Space.xxl)

        HabitPatterns(habitID: habit.id)

        VStack(alignment: .leading, spacing: 0) {
            LinkRow("Every entry") { navigator.open(.habitEntries(id: habit.id)) }
            LinkRow("Patterns") { navigator.open(.patterns(habitID: habit.id)) }
            if habit.strength != nil { LinkRow("What's still in you") { navigator.open(.stillInYou) } }
        }
        .padding(.top, Space.xl)

        if !habit.locked {
            VStack(alignment: .leading, spacing: 0) {
                LinkRow("Your line", value: lineWords(habit)) { navigator.start(.habitLine(id: habit.id)) }
                LinkRow("Edit this habit") { navigator.start(.habitEdit(id: habit.id)) }
                if habit.archived {
                    LinkRow("Bring it back", chevron: false) { Task { await bringBack(habit) } }
                } else {
                    LinkRow("Archive", ink: .muted, chevron: false) { Task { await archive(habit) } }
                }
            }
            .padding(.top, Space.xxl)

            if let names = habit.aliases, !names.isEmpty {
                otherNames(names, of: habit).padding(.top, Space.xl)
            }
        }

        VStack(alignment: .leading, spacing: 0) {
            if !habit.archived {
                LinkRow("Log an urge") { navigator.start(.urge(habitID: habit.id)) }
            }
            LinkRow("Make a report") { navigator.start(.report(habitID: habit.id)) }
        }
        .padding(.top, Space.xxl)
    }

    /// The small chart: a tap opens Trends on this habit; "See all of it" opens it at All time.
    private func lastThirtyDays(_ selection: TrendsSelection, book: FigureBook, coverage: Coverage) -> some View {
        let figures = ChartFigures(selection.spec, book: book, locale: journal.locale)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                navigator.showTrends(selection)
            } label: {
                VStack(alignment: .leading, spacing: Space.m) {
                    HStack(spacing: Space.s) {
                        Text("The last 30 days").type(TypeScale.rowTitle)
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
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The last 30 days")
            .accessibilityValue(coverage.isComplete ? figures.summary : "")
            .accessibilityAddTraits(.isButton)
            CoverageLine(coverage: coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
            QuietButton("See all of it") {
                var all = selection
                all.range = .all
                navigator.showTrends(all)
            }
            .padding(.top, Space.xs)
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

    private func lineWords(_ habit: Habit) -> String {
        guard let line = habit.line else { return "None" }
        return "\(journal.amountWords(line.amount, of: habit)) a \(line.period.rawValue)"
    }

    private func otherNames(_ names: [String], of habit: Habit) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Other names").type(TypeScale.bodyS, .muted)
            WordFlow(spacing: Space.xs) {
                ForEach(names, id: \.self) { name in
                    Button {
                        Task { await remove(name, from: habit) }
                    } label: {
                        HStack(spacing: Space.xs) {
                            Text(name).type(TypeScale.bodyS, .muted)
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(look.palette.muted.color)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, Space.s)
                        .frame(minHeight: Sizes.hitTarget)
                        .overlay(Capsule().strokeBorder(look.palette.line.color, lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(name)")
                }
            }
        }
        .changes(on: names)
    }

    private func remove(_ name: String, from habit: Habit) async {
        var input = HabitEdit.Input(habitId: habit.id)
        input.aliases = .set((habit.aliases ?? []).filter { $0 != name })
        await journal.run(HabitEdit.self, input, confirmed: true)
    }

    private func archive(_ habit: Habit) async {
        let receipt = await journal.run(HabitArchive.self, HabitRef(habitId: habit.id), confirmed: true)
        if receipt?.outcome == .applied { navigator.back() }
    }

    private func bringBack(_ habit: Habit) async {
        await journal.run(HabitUnarchive.self, HabitRef(habitId: habit.id), confirmed: true)
    }
}

extension JournalModel {
    /// "glasses", "glass": the habit's unit word for `count`, as `amountWords` says it.
    func unitWord(_ count: Double, of habit: Habit) -> String {
        String(amountWords(count, of: habit).dropFirst(number(count).count + 1))
    }
}
