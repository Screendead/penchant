import Engine
import Kit
import Store
import SwiftUI

/// Log › A meal: what, how much, check and save. `editing` opens the check page on a saved meal, with Delete.
struct MealFlow: View {
    var day: DayKey? = nil
    var editing: String? = nil
    @Environment(Navigator.self) private var navigator

    init(day: DayKey) { self.day = day }
    init(editing: String) { self.editing = editing }

    var body: some View { Stub(name: "A meal", close: { navigator.endFlow() }) }
}

/// A logged meal in the conversation.
struct MealCard: View {
    let mealID: String

    var body: some View { EmptyView() }
}
