import Kit
import Store
import SwiftUI

/// A habit's page: the day's count and entries, +1, Edit, Your line, Archive.
struct HabitScreen: View {
    let habitID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(habitID: String) { self.habitID = habitID }

    var body: some View {
        Page("Habit", back: { navigator.back() }) {
            Text(journal.habit(habitID)?.name ?? "Habit").type(TypeScale.displayXL)
        }
    }
}
