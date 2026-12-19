import Engine
import Kit
import SwiftUI

/// The Needs walk-through: `journal.walkThrough`'s pages one at a time, each drawn by `Need.page(done:)`, with
/// "Not now" (`journal.notNow()`, then `navigator.endFlow()`); after the last page the app is in the conversation.
struct NeedsWalkThrough: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Needs", close: { navigator.endFlow() }) }
}
