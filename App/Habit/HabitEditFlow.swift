import Kit
import Store
import SwiftUI

/// A habit's name and unit: a new habit when `habitID` is nil.
struct HabitEditFlow: View {
    let habitID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(habitID: String?) { self.habitID = habitID }

    var body: some View { Stub(name: habitID == nil ? "New habit" : "Edit habit", close: { navigator.endFlow() }) }
}
