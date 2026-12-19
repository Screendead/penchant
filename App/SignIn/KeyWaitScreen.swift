import Kit
import Store
import SwiftUI

/// Signed in, waiting for the journal key to arrive and the server to answer.
struct KeyWaitScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look
    @State private var slow: Bool
    @State private var problem: String?

    /// After this long with no answer the page says so.
    static let patience: Duration = .seconds(10)

    init(slow: Bool = false) { _slow = State(initialValue: slow) }

    var body: some View {
        FlowPage(
            "Opening your journal", centered: true,
            secondary: FlowAction("Sign out") { Task { problem = await signOut() } }
        ) {
            VStack(spacing: Space.l) {
                ProgressView().controlSize(.large).tint(look.palette.muted.color)
                if slow {
                    Text("No answer yet. Check this phone is online.")
                        .type(TypeScale.body, .muted)
                        .multilineTextAlignment(.center)
                }
                ProblemLine(text: problem).multilineTextAlignment(.center)
            }
            .changes(on: slow)
        }
        .task {
            try? await Task.sleep(for: Self.patience)
            slow = true
        }
    }

    private func signOut() async -> String? {
        switch await app.signOut() {
        case nil: nil
        case .unsynced, .failed: "Couldn't sign out. Try again."
        }
    }
}
