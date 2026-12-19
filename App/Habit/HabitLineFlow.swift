import Kit
import Store
import SwiftUI

/// "Your line": the amount a day or a week the person sets for a habit.
struct HabitLineFlow: View {
    let habitID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(habitID: String) { self.habitID = habitID }

    var body: some View { Stub(name: "Your line", close: { navigator.endFlow() }) }
}
