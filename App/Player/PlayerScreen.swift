import Engine
import Kit
import Store
import SwiftUI

/// The running session. It shows `SessionHost.run` and sends it ops; closing it ends nothing.
struct PlayerScreen: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Session", close: { navigator.endFlow() }) }
}

struct SessionPreviewFlow: View {
    let ref: String
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Session", close: { navigator.endFlow() }) }
}

struct SessionFeedbackFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "How was it?", close: done ?? { navigator.endFlow() }) }
}

struct MorningCheckFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "How do you feel today?", close: done ?? { navigator.endFlow() }) }
}

/// A session in the conversation, with Start.
struct SessionPreviewCard: View {
    let ref: String

    var body: some View { EmptyView() }
}
