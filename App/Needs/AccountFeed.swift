import Engine
import Foundation
import Observation
import SwiftUI

/// Refused changes and the recovery key's state for one signed-in journal, kept in `journal.account` for the
/// engine and here for the Need pages. One per `JournalModel`; it stops when the source's streams end at sign-out.
@MainActor @Observable final class AccountFeed {
    private(set) var refused: [RefusedChange] = []
    private(set) var key = RecoveryKeyFacts()
    /// False until the server's key record has been read once.
    private(set) var keyKnown = false
    private(set) var refusedKnown = false

    @ObservationIgnored private let source: any AccountSource
    @ObservationIgnored private weak var journal: JournalModel?

    init(source: any AccountSource, journal: JournalModel) {
        self.source = source
        self.journal = journal
        Task { [weak self] in
            for await list in source.refusedChanges() {
                guard let self else { return }
                self.refused = list
                self.refusedKnown = true
                self.journal?.account.refusedWrites = list.count
                self.journal?.account.oldestRefusedAt = list.map(\.seenAt).min()
            }
        }
        Task { [weak self] in
            for await facts in source.recoveryKey() {
                guard let self else { return }
                self.took(facts)
            }
        }
    }

    func dismiss(_ change: RefusedChange) async { await source.dismiss(change) }

    /// After the type-back check. False when the server could not be reached.
    func markRecoveryKeySaved() async -> Bool {
        guard await source.markRecoveryKeySaved() else { return false }
        var facts = key
        facts.savedAt = facts.savedAt ?? journal?.clock() ?? Date()
        took(facts)
        return true
    }

    private func took(_ facts: RecoveryKeyFacts) {
        key = facts
        keyKnown = true
        journal?.account.recoveryKeySavedAt = facts.savedAt
    }
}

extension EnvironmentValues {
    @Entry var accountFeed: AccountFeed? = nil
}

/// Gives `content` an account feed over `account`, for previews and renders.
struct PreviewAccountHost<Content: View>: View {
    let account: PreviewAccount
    @ViewBuilder let content: () -> Content
    @Environment(JournalModel.self) private var journal
    @State private var feed: AccountFeed?

    var body: some View {
        ZStack {
            if let feed { content().environment(\.accountFeed, feed) }
        }
        .task {
            let made = AccountFeed(source: account, journal: journal)
            // The first answers arrive on the next turns of the main actor; the page draws once they have.
            while !made.keyKnown || !made.refusedKnown { try? await Task.sleep(for: .milliseconds(10)) }
            feed = made
        }
    }
}
