import Kit
import Store
import SwiftUI

/// Signed in, waiting for the journal key to arrive and the server to answer.
struct KeyWaitScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look
    @State private var waiting: Bool
    @State private var slow: Bool
    @State private var problem: String?

    /// Most openings are over sooner, and show no page of their own.
    static let quick: Duration = .seconds(1)
    /// After this long with no answer the page says so.
    static let patience: Duration = .seconds(10)

    init(slow: Bool = false) {
        _waiting = State(initialValue: slow)
        _slow = State(initialValue: slow)
    }

    var body: some View {
        Group {
            if waiting { page } else { StartGround() }
        }
        .changes(on: waiting)
        .task {
            try? await Task.sleep(for: Self.quick)
            waiting = true
            try? await Task.sleep(for: Self.patience)
            slow = true
        }
    }

    private var page: some View {
        FlowPage(
            "Opening your journal", centered: true,
            secondary: FlowAction("Sign out") { Task { problem = await signOut() } }
        ) {
            VStack(spacing: Space.l) {
                WaitMark()
                if slow {
                    Text("No answer yet. Check this phone is online.")
                        .type(TypeScale.body, .muted)
                        .multilineTextAlignment(.center)
                }
                ProblemLine(text: problem).multilineTextAlignment(.center)
            }
            .changes(on: slow)
        }
    }

    private func signOut() async -> String? {
        switch await app.signOut() {
        case nil: nil
        case .unsynced, .failed: "Couldn't sign out. Try again."
        }
    }
}
