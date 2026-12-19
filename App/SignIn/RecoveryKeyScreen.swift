import Kit
import Store
import SwiftUI

/// Type the recovery key while the key may still arrive from another device; "Start a new journal" is reached only
/// from here.
struct RecoveryKeyScreen: View {
    let otherKeyHere: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look
    @State private var text: String
    @State private var problem: String?
    @State private var lost: Bool
    @FocusState private var focused: Bool

    init(otherKeyHere: Bool) { self.init(otherKeyHere: otherKeyHere, text: "") }

    init(otherKeyHere: Bool, text: String, problem: String? = nil, lost: Bool = false) {
        self.otherKeyHere = otherKeyHere
        _text = State(initialValue: text)
        _problem = State(initialValue: problem)
        _lost = State(initialValue: lost)
    }

    var body: some View {
        if lost {
            StartNewJournalScreen(back: { lost = false })
        } else {
            FlowPage(
                "Your recovery key",
                leave: FlowAction("Sign out") { Task { await signOut() } },
                primary: FlowAction("Open my journal", enabled: !text.isEmpty) { unlock() },
                secondary: FlowAction("I've lost it") { lost = true }
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    KitField("Recovery key", text: $text)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($focused)
                        .onSubmit { if !text.isEmpty { unlock() } }
                        .onChange(of: text) { problem = nil }
                    ProblemLine(text: problem)
                    waiting.padding(.top, Space.xxxl)
                }
            }
        }
    }

    /// The key can still arrive by iCloud Keychain while this page is open.
    private var waiting: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            ProgressView().controlSize(.small).tint(look.palette.muted.color)
            Text(
                otherKeyHere
                    ? "The key on this phone opens an older journal. Waiting for the current one from your other devices."
                    : "Waiting for it from your other Apple devices."
            )
            .type(TypeScale.bodyS, .muted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func unlock() {
        problem = app.unlock(recoveryKeyText: text).words
    }

    private func signOut() async {
        if await app.signOut() != nil { problem = "Couldn't sign out. Try again." }
    }
}
