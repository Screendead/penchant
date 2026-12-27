import Engine
import Kit
import Store
import SwiftUI

/// History › Patterns: what stands out in each habit, drawn, then what changed and when. With `habitID` it is that habit's alone, as its page links it.
struct PatternsScreen: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    private var habits: [Habit] { journal.activeHabits.filter { habitID == nil || $0.id == habitID } }

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text(habitID.flatMap { journal.habit($0)?.name } ?? "Patterns")
                .type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            let standing = PatternCards.standing(patterns.report, habits: habits)
            if standing.isEmpty {
                if patterns.report != nil { EmptyPlace("Nothing stands out yet", art: .chart) }
            } else {
                PatternCards(habits: habits, standing: standing).padding(.top, Space.m)
            }
            if patterns.report != nil { StillCollecting(habits: habits.filter { h in !standing.contains { $0.habitID == h.id } }) }
            // Busy evenings are the one pattern that waits for something to be connected.
            if habitID == nil, patterns.calendarAccess != .allowed {
                RowGroup { LinkRow("Connect your calendar", value: "Busy evenings") { navigator.start(.connectCalendar) } }
            }
            PatternsHeading("What changed and when")
            MarkedDates(habitID: habitID).padding(.top, Space.xs)
        }
        .task { await patterns.refresh(journal, fresh: true) }
    }
}

struct PatternsHeading: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        GroupLabel(words).padding(.top, RowGroup<EmptyView>.gap)
    }
}
