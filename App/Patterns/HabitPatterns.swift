import Engine
import Kit
import Store
import SwiftUI

/// On a habit's page: what stands out in it, from the kept report, so the page never runs the engine.
struct HabitPatterns: View {
    let habitID: String
    @Environment(PatternsModel.self) private var patterns
    @Environment(JournalModel.self) private var journal

    var body: some View {
        if let habit = journal.habit(habitID) {
            let standing = PatternCards.standing(patterns.report, habits: [habit])
            if !standing.isEmpty {
                PatternCard(habit: habit, patterns: standing, titled: false).padding(.top, RowGroup<EmptyView>.gap)
            }
        }
    }
}
