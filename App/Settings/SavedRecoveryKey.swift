import Kit
import Store
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Your data › Recovery key once it has been saved: the key again, to read, copy or share. With App lock on it
/// waits for Face ID or the passcode first, since a phone handed over unlocked is past the lock already.
struct SavedRecoveryKeyPage: View {
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @State private var proved = false

    var body: some View {
        let hidden = app.appLock.on && !proved
        FlowPage(
            "Your recovery key",
            eyebrow: (account?.key.savedAt).map { "Saved \(journal.dayWords(journal.days.day(containing: $0)))" },
            leave: FlowAction("Close", action: done), primary: hidden ? FlowAction("Show the key") { Task { await prove() } } : nil
        ) {
            if let text = account?.key.text {
                if !hidden { RecoveryKeyCard(text: text) }
            } else {
                Text("This phone doesn\u{2019}t hold it.").type(TypeScale.bodyL)
            }
        }
        .task { if hidden { await prove() } }
    }

    private func prove() async { proved = await app.appLock.prove() }
}

/// The key's eight groups, with Copy and Share.
struct RecoveryKeyCard: View {
    let text: String
    @State private var copied = false

    var body: some View {
        VStack(spacing: Space.s) {
            Text(text)
                .type(TypeScale.monoL)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity)
                .padding(Space.xl)
                .card(.pane)
                .accessibilityLabel(text.map { String($0) }.joined(separator: " "))
                .privacySensitive()
            HStack(spacing: Space.s) {
                QuietButton(copied ? "Copied" : "Copy", action: copy)
                QuietButton("Share") { ShareSheet.present([text]) {} }
            }
        }
    }

    private func copy() {
        // Local only, and gone after five minutes: a recovery key must not reach other devices' clipboards.
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: text]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
        copied = true
    }
}
