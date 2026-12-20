import Kit
import SwiftUI

/// Change email: the new address, then a link sent to it; the email changes once the link is opened there. A
/// sign-in too old for the change asks the person to prove it's them, then sends again.
struct ChangeEmailFlow: View {
    enum Stage: Equatable {
        case address
        case proving(AccountDetails)
        case sent(String)
    }

    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @State private var stage: Stage
    @State private var email: String
    @State private var current: String?
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    init() { self.init(stage: .address) }

    init(stage: Stage, email: String = "", problem: String? = nil) {
        _stage = State(initialValue: stage)
        _email = State(initialValue: email)
        _problem = State(initialValue: problem)
    }

    private var trimmed: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var sendable: Bool { trimmed.contains("@") && !busy }

    var body: some View {
        Group {
            switch stage {
            case .address: address
            case .proving(let details):
                ProveIdentityPage(details: details) { proof in
                    stage = .address
                    if proof != nil { Task { await send(proved: true) } }
                }
            case .sent(let to): sent(to)
            }
        }
        .changes(on: stage)
        .task { current = await app.account?.details()?.email }
    }

    private var address: some View {
        FlowPage(
            "Your new email", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction(busy ? "Sending" : "Send the link", enabled: sendable) { Task { await send(proved: false) } }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                KitField("Email", text: $email)
                    .accessibilityIdentifier("changeEmail.email")
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($focused)
                    .onSubmit { if sendable { Task { await send(proved: false) } } }
                ProblemLine(text: problem)
            }
        }
        .onAppear { focused = true }
    }

    private func sent(_ to: String) -> some View {
        FlowPage(
            "Open the link sent to \(to)", centered: true,
            primary: FlowAction("Done") { navigator.endFlow() })
    }

    /// Proof is asked for at most once a send: a second refusal after proving shows as a failure.
    private func send(proved: Bool) async {
        let to = trimmed
        if to.caseInsensitiveCompare(current ?? "") == .orderedSame {
            problem = "That's already your email."
            return
        }
        guard let account = app.account else {
            problem = AccountWords.failure(.failed)
            return
        }
        busy = true
        problem = nil
        let failure = await account.changeEmail(to: to)
        busy = false
        switch failure {
        case nil: stage = .sent(to)
        case .needsProof where !proved:
            if let details = await account.details() {
                stage = .proving(details)
            } else {
                problem = AccountWords.failure(.failed)
            }
        default: problem = AccountWords.failure(failure)
        }
    }
}
