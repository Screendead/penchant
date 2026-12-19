import Kit
import SwiftUI

/// An urge: which habit (when `habitID` is nil), how strong, then its receipt with the urge counts in plain words
/// and "Ask me in 15 minutes?" (`journal.urgeFollowUps`, a `.stillThere` notification through `\.notifier`).
struct UrgeFlow: View {
    let habitID: String?
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Urge", close: { navigator.endFlow() }) }
}

/// "Still there?" for one urge: passed, still there, or had one (`UrgeResolve`). `done` is set inside the Needs
/// walk-through; alone, the flow closes itself.
struct StillThereFlow: View {
    let urgeID: String
    var done: (() -> Void)?
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Still there?", close: done ?? { navigator.endFlow() }) }
}
