import Kit
import Store
import SwiftUI

/// "What are you logging?"
struct LogChooser: View {
    let day: DayKey
    @State private var more: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look

    static let perPage = 6

    /// `more` opens on the second page, for renders.
    init(day: DayKey, more: Bool = false) {
        self.day = day
        _more = State(initialValue: more)
    }

    /// A locked habit takes no entries, so it is not offered.
    private var habits: [Habit] { journal.activeHabits.filter { !$0.locked } }

    /// A meal joins the first page while Food is in the bar; otherwise it waits under Something else.
    private var mealFirst: Bool { journal.chosen.contains(.food) }

    /// Mood joins the first page only when the person chose it at first run.
    private var moodFirst: Bool { app.trackedAreas?.contains(.mood) ?? false }

    /// The first page holds the habits, Read a label, and A meal and Mood where chosen, six rows at most.
    private var habitSlots: Int { Self.perPage - 1 - (mealFirst ? 1 : 0) - (moodFirst ? 1 : 0) }

    var body: some View {
        let all = habits
        let overflow = all.count > habitSlots
        ZStack {
            if more {
                FlowPage("Something else", back: { more = false }, leave: FlowAction("Close") { navigator.endFlow() }) {
                    VStack(spacing: ChoiceRow.gap) {
                        if overflow { rows(Array(all.dropFirst(habitSlots))) }
                        // Each row's flow belongs to its own owner; the chooser only routes.
                        if !mealFirst { meal }
                        // A household's shelves keep no shops yet; the spine routes them to the person's own.
                        if !journal.shelfHome.shared { ChoiceRow("A shop") { navigator.start(.shop(id: nil)) } }
                        ChoiceRow("An urge") { navigator.start(.urge(habitID: nil)) }
                        ChoiceRow("A note") { navigator.start(.dayNote(day: day)) }
                        ChoiceRow("A workout") { navigator.start(.workout) }
                        ChoiceRow("Weight") { navigator.start(.weight) }
                        if !moodFirst { ChoiceRow("Mood") { navigator.start(.mood(entryID: nil)) } }
                    }
                }
                .transition(look.transition(.move(edge: .trailing)))
            } else {
                FlowPage(
                    "What are you logging?", leave: FlowAction("Close") { navigator.endFlow() },
                    secondary: FlowAction("Something else") { more = true }
                ) {
                    VStack(spacing: ChoiceRow.gap) {
                        if all.isEmpty {
                            ChoiceRow("Add a habit") { navigator.start(.habitNew) }
                        } else {
                            rows(Array(all.prefix(habitSlots)))
                        }
                        ChoiceRow("Read a label") { navigator.start(.label(.log(day: day))) }
                        if mealFirst { meal }
                        if moodFirst { ChoiceRow("Mood") { navigator.start(.mood(entryID: nil)) } }
                    }
                }
                .transition(look.transition(.move(edge: .leading)))
            }
        }
        .changes(on: more)
    }

    private var meal: some View { ChoiceRow("A meal") { navigator.start(.meal(day: day)) } }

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
