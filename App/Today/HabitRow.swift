import Kit
import Store
import SwiftUI

/// One habit on Today: mark, name, the day's count, +1.
struct HabitRow: View {
    let habit: Habit
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(habit: Habit) { self.habit = habit }

    var body: some View { Text(habit.name).type(TypeScale.bodyL) }
}
