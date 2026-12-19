import Kit
import Store
import SwiftUI

/// "What are you logging?"
struct LogChooser: View {
    let day: DayKey
    @State private var more: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    static let perPage = 6

    /// `more` opens on the second page, for renders.
    init(day: DayKey, more: Bool = false) {
        self.day = day
        _more = State(initialValue: more)
    }

    /// A locked habit takes no entries, so it is not offered.
    private var habits: [Habit] { journal.activeHabits.filter { !$0.locked } }

    var body: some View {
        let all = habits
        let overflow = all.count > Self.perPage
        ZStack {
            if more {
                FlowPage("Something else", back: { more = false }, leave: FlowAction("Close") { navigator.endFlow() }) {
                    VStack(spacing: ChoiceRow.gap) {
                        if overflow { rows(Array(all.dropFirst(Self.perPage - 1))) }
                        // Each row's flow belongs to its own owner; the chooser only routes.
                        ChoiceRow("Mood") { navigator.start(.mood(entryID: nil)) }
                        ChoiceRow("Urge") { navigator.start(.urge(habitID: nil)) }
                        ChoiceRow("Weight") { navigator.start(.weight) }
                        ChoiceRow("Workout") { navigator.start(.workout) }
                        ChoiceRow("Note") { navigator.start(.dayNote(day: day)) }
                        ChoiceRow("Read a label") { navigator.start(.label(.log(day: day))) }
                    }
                }
                .transition(look.transition(.move(edge: .trailing)))
            } else {
                FlowPage(
                    "What are you logging?", leave: FlowAction("Close") { navigator.endFlow() },
                    secondary: FlowAction("Something else") { more = true }
                ) {
                    if all.isEmpty {
                        ChoiceRow("Add a habit") { navigator.start(.habitNew) }
                    } else {
                        rows(overflow ? Array(all.prefix(Self.perPage - 1)) : all)
                    }
                }
                .transition(look.transition(.move(edge: .leading)))
            }
        }
        .changes(on: more)
    }

    private func rows(_ list: [Habit]) -> some View {
        VStack(spacing: ChoiceRow.gap) {
            ForEach(list, id: \.id) { habit in
                ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id)) {
                    navigator.start(.logHabit(id: habit.id, day: day))
                }
            }
        }
    }
}
