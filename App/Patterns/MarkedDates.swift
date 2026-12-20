import Engine
import Kit
import Store
import SwiftUI

/// The dates the person marked, each with the habit's four weeks before and after, and Mark a date.
struct MarkedDates: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        let input = patterns.input(journal)
        let shown = patterns.markers.filter { habitID == nil || $0.habitID == nil || $0.habitID == habitID }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown) { marker in
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(marker.name).type(TypeScale.rowTitle)
                    Text(marker.dayKey.map { journal.dayWords($0) } ?? marker.day).type(TypeScale.body, .muted)
                    ForEach(lines(marker, input.journal), id: \.self) { Text($0).type(TypeScale.body) }
                }
                .padding(.vertical, Space.m)
            }
            LinkRow("Mark a date") { navigator.start(.markDate(habitID: habitID)) }
        }
        .padding(.top, Space.s)
    }

    /// "Wine: 1.9 a day before. 1.2 a day after."
    private func lines(_ marker: DateMarker, _ days: JournalDays) -> [String] {
        guard let day = marker.dayKey else { return [] }
        let about = journal.activeHabits.filter { h in (marker.habitID ?? habitID).map { $0 == h.id } ?? true }
        return about.compactMap { habit in
            Chapters.compare(habit.id, around: day, journal: days, today: journal.today).line.map { "\(habit.name): \($0)" }
        }
    }
}
