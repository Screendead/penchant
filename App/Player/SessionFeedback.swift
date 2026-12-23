import Actions
import Kit
import Store
import SwiftUI

/// How it went, straight after: a feeling, or nothing to report.
struct SessionFeedbackFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal

    private static let choices: [(Felt, String)] = [
        (.good, "Good"), (.fine, "Fine"), (.drained, "Drained"), (.worse, "Worse than before"),
    ]

    var body: some View {
        FlowPage(
            "How was it?", leave: FlowAction("Close") { close() },
            secondary: FlowAction("Nothing to report") { save(.init(logID: logID)) }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.choices, id: \.0) { felt, words in
                    ChoiceRow(words) { save(.init(logID: logID, felt: felt)) }
                }
            }
        }
    }

    private func save(_ input: SessionFeedbackSave.Input) {
        Task {
            await journal.run(SessionFeedbackSave.self, input)
            close()
        }
    }

    private func close() { (done ?? { navigator.endFlow() })() }
}

/// The morning after: how the body feels.
struct MorningCheckFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal

    private static let choices: [(Felt, String)] = [
        (.good, "Good"), (.fine, "Fine"), (.drained, "Tired or sore"), (.worse, "Hurting"),
    ]

    var body: some View {
        FlowPage("How do you feel today?", leave: FlowAction("Close") { close() }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.choices, id: \.0) { felt, words in
                    ChoiceRow(words) {
                        Task {
                            await journal.run(SessionMorningCheck.self, .init(logID: logID, felt: felt))
                            close()
                        }
                    }
                }
            }
        }
    }

    private func close() { (done ?? { navigator.endFlow() })() }
}
