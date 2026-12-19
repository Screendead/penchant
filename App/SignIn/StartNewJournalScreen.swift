import Kit
import Store
import SwiftUI

/// Confirms "Start a new journal".
struct StartNewJournalScreen: View {
    let back: () -> Void
    @Environment(AppModel.self) private var app
    @State private var busy = false
    @State private var problem: String?

    init(back: @escaping () -> Void) { self.back = back }

    var body: some View {
        FlowPage(
            "Start a new journal?", back: back,
            primary: FlowAction("Start a new journal", enabled: !busy) { start() },
            secondary: FlowAction("Keep looking", enabled: !busy, action: back)
        ) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Without the recovery key, no one can open your old entries. They stay unreadable for good.")
                    .type(TypeScale.bodyL)
                    .fixedSize(horizontal: false, vertical: true)
                ProblemLine(text: problem)
            }
        }
    }

    private func start() {
        busy = true
        problem = nil
        Task {
            let started = await app.startNewJournal()
            busy = false
            if !started { problem = "Couldn't start a new journal. Try again." }
        }
    }
}
