import Kit
import SwiftUI

/// The one check-in: the 0 to 5 urge scale (`CheckInAnswer`), then the mood field (`MoodNew`, via `checkIn`).
/// After its window: "This check-in has closed." `done` is set inside the Needs walk-through.
struct CheckInFlow: View {
    let promptID: String
    var done: (() -> Void)?
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Check-in", close: done ?? { navigator.endFlow() }) }
}
