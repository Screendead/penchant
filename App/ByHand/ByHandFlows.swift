import Kit
import Store
import SwiftUI

/// A note about one day (`DayNoteSet`; empty text clears it).
struct DayNoteFlow: View {
    let day: DayKey
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Note", close: { navigator.endFlow() }) }
}

/// A weight by hand, in the units from Settings (`WeightLog`); tape measures on an optional second page.
struct WeightFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Weight", close: { navigator.endFlow() }) }
}

/// A workout by hand: type, start and minutes, then distance and effort (`WorkoutLog`).
struct WorkoutFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Workout", close: { navigator.endFlow() }) }
}
