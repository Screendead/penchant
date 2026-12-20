import Engine
import Kit
import Store
import SwiftUI

/// What changed and when: the steady stretches with the marked dates placed on them, then each marked date with the
/// habit's four weeks before and after, and Mark a date.
struct MarkedDates: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.removingMarker) private var removingAtStart
    @State private var removing: DateMarker?

    var body: some View {
        let input = patterns.input(journal)
        let shown = patterns.markers.filter { habitID == nil || $0.habitID == nil || $0.habitID == habitID }
        let chapters = patterns.report?.changes ?? []
        VStack(alignment: .leading, spacing: 0) {
            if !chapters.isEmpty {
                ChaptersView(chapters: chapters, habitID: habitID, markers: shown)
                    .padding(.top, Space.m)
                    .padding(.bottom, Space.l)
            }
            ForEach(shown) { marker in
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(marker.name).type(TypeScale.rowTitle)
                        Text(marker.dayKey.map { journal.dayWords($0) } ?? marker.day).type(TypeScale.body, .muted)
                        ForEach(lines(marker, input.journal), id: \.self) { Text($0).type(TypeScale.body) }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    QuietButton("Remove") { removing = marker }
                        .accessibilityLabel("Remove \(marker.name)")
                }
                .padding(.vertical, Space.m)
            }
            LinkRow("Mark a date") { navigator.start(.markDate(habitID: habitID)) }
        }
        .padding(.top, Space.s)
        .confirmationDialog(
            removing.map { "Remove \($0.name)?" } ?? "", isPresented: removingShown, titleVisibility: .visible,
            presenting: removing
        ) { marker in
            Button("Remove", role: .destructive) { remove(marker) }
        }
        .onAppear {
            if let id = removingAtStart { removing = patterns.markers.first { $0.id == id } }
        }
    }

    private var removingShown: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    /// "Wine: 1.9 a day before. 1.2 a day after."
    private func lines(_ marker: DateMarker, _ days: JournalDays) -> [String] {
        guard let day = marker.dayKey else { return [] }
        let about = journal.activeHabits.filter { h in (marker.habitID ?? habitID).map { $0 == h.id } ?? true }
        return about.compactMap { habit in
            Chapters.compare(habit.id, around: day, journal: days, today: journal.today).line.map { "\(habit.name): \($0)" }
        }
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

extension EnvironmentValues {
    /// Renders only: the marked date whose Remove dialog shows.
    @Entry var removingMarker: String? = nil
}
