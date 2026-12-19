import Kit
import Store
import SwiftUI

/// The amount, the time, then "What was going on?" for one habit.
struct LogHabitFlow: View {
    let habitID: String
    let day: DayKey
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(habitID: String, day: DayKey) {
        self.habitID = habitID
        self.day = day
    }

    var body: some View { Stub(name: "How much?", close: { navigator.endFlow() }) }
}
