import Engine
import Kit
import Store
import SwiftUI

/// What changed and when: each habit's steady stretches as steps with the marked dates on them, then each marked date
/// with the four weeks before and after it, and Mark a date.
struct MarkedDates: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.removingMarker) private var removingAtStart
    @State private var removing: DateMarker?
    /// By marked date, each habit's average a day over the four weeks before and after, where both are known.
    @State private var compared: [String: [MarkerCard.Row]] = [:]

    var body: some View {
        let shown = patterns.markers.filter { habitID == nil || $0.habitID == nil || $0.habitID == habitID }
        let chapters = patterns.report?.changes ?? []
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: Space.xs) {
                ForEach(series(chapters), id: \.self) { one in
                    ChapterChart(series: one, chapters: chapters, markers: shown.filter { $0.habitID == nil || $0.habitID == one })
                }
                ForEach(shown) { marker in
                    MarkerCard(marker: marker, compared: compared[marker.id] ?? []) { removing = marker }
                }
            }
            AddButton("Mark a date") { navigator.start(.markDate(habitID: habitID)) }
        }
        .confirmationDialog(
            removing.map { "Remove \($0.name)?" } ?? "", isPresented: removingShown, titleVisibility: .visible,
            presenting: removing
        ) { marker in
            Button("Remove", role: .destructive) { remove(marker) }
        }
        .task(id: Key(markers: patterns.markers, whole: journal.wholeRevision)) { compared = await compare() }
        .onAppear {
            if let id = removingAtStart { removing = patterns.markers.first { $0.id == id } }
        }
    }

    private var removingShown: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    /// The habits, sessions and weight that ever changed level, those in the last stretch first.
    private func series(_ chapters: [Chapter]) -> [String] {
        var out: [String] = []
        for level in chapters.reversed().flatMap(\.levels) where !out.contains(level.series) {
            guard habitID == nil || level.series == habitID, chapters.filter({ $0.levels.contains { $0.series == level.series } }).count > 1
            else { continue }
            guard journal.habit(level.series) != nil || [Chapters.sessions, Chapters.weight].contains(level.series) else { continue }
            out.append(level.series)
        }
        return out
    }

    private struct Key: Hashable {
        let markers: [DateMarker]
        let whole: Int
    }

    private func compare() async -> [String: [MarkerCard.Row]] {
        let markers = patterns.markers.filter { $0.dayKey != nil }
        guard let first = markers.compactMap(\.dayKey).min() else { return [:] }
        let entries = await journal.entries(from: first.adding(days: -MarkedComparison.days))
        let habits = journal.activeHabits, all = journal.habits, model = journal.days, today = journal.today, mine = habitID
        return await Task.detached(priority: .userInitiated) {
            let days = JournalDays(dayModel: model, habits: all.map(HabitInfo.init(habit:)), uses: entries.map(HabitUse.init(entry:)))
            return Dictionary(uniqueKeysWithValues: markers.map { marker in
                let about = habits.filter { h in (marker.habitID ?? mine).map { $0 == h.id } ?? true }
                let rows = about.compactMap { habit -> MarkerCard.Row? in
                    let made = Chapters.compare(habit.id, around: marker.dayKey!, journal: days, today: today)
                    // Within a tenth of each other says nothing changed: nothing to draw.
                    guard let before = made.before, let after = made.after, abs(after - before) >= 0.1 * max(before, after),
                        max(before, after) > 0
                    else { return nil }
                    return MarkerCard.Row(habit: habit, before: before, after: after)
                }
                return (marker.id, rows)
            })
        }.value
    }

    /// Removes it through `marker.remove` once the dialog's Remove is tapped; once it lands, an Undo that marks it
    /// again.
    private func remove(_ marker: DateMarker) {
        Task {
            guard await patterns.unmark(marker.id) else { return }
            journal.offer(SettingChange(changes: [:], previous: [:]), words: "Removed \(marker.name).") {
                Task { await patterns.mark(marker) }
            }
        }
    }
}

/// A marked date: its day, its name, and each habit's average before and after as two bars.
private struct MarkerCard: View {
    struct Row: Sendable {
        let habit: Habit
        let before: Double
        let after: Double
    }

    let marker: DateMarker
    let compared: [Row]
    let remove: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(marker.name).type(TypeScale.rowTitle)
                    Text(marker.dayKey.map { ChapterWords.date($0, journal: journal) } ?? marker.day).type(TypeScale.bodyS, .muted)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                QuietButton("Remove", action: remove).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityLabel("Remove \(marker.name)")
            }
            ForEach(compared, id: \.habit.id) { row in
                let top = max(row.before, row.after, .ulpOfOne)
                let ink = look.habitInk(slot: journal.slot(of: row.habit.id))
                AdaptiveRow(spacing: Space.s) {
                    Text(row.habit.name).type(TypeScale.label).lineLimit(1).frame(minWidth: 76, alignment: .leading)
                    VStack(spacing: Space.xxs) {
                        ShareBar(share: row.before / top, ink: ink.opacity(0.4))
                        ShareBar(share: row.after / top, ink: ink)
                    }
                    Text("\(words(row.before)) to \(words(row.after)) a day").type(TypeScale.bodyS, .muted).fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.habit.name), \(words(row.before)) a day before, \(words(row.after)) after")
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
    }

    private func words(_ x: Double) -> String { journal.number((x * 10).rounded() / 10) }
}

extension EnvironmentValues {
    /// Renders only: the marked date whose Remove dialog shows.
    @Entry var removingMarker: String? = nil
}
