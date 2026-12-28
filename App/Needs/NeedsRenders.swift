import Actions
import Engine
import Kit
import Store
import SwiftUI

enum NeedsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            // The launch with three things due opens on the first question.
            RenderCase("needs", seed: .needsDue) { _ in
                PreviewAccountHost(account: PreviewAccount()) { NeedsWalkThrough() }
            },
            RenderCase("needs-walk-still", seed: .needsDue) { _ in
                PreviewAccountHost(account: PreviewAccount()) { NeedsWalkThrough(opensAt: 1) }
            },
            RenderCase("needs-walk-last", seed: .needsDue, prepare: refused) { _ in
                PreviewAccountHost(account: refusedAccount) { NeedsWalkThrough(opensAt: 2) }
            },
            RenderCase("needs-gaps", seed: .needsDue) { journal in
                page(journal, .yesterdaysGaps) { YesterdaysGapsPage(need: $0, done: {}) }
            },
            RenderCase("needs-refused", seed: .needsDue, prepare: refused) { journal in
                page(journal, .refusedChanges, account: refusedAccount) { RefusedChangesPage(need: $0, done: {}) }
            },
            RenderCase("needs-first", seed: .noEntries) { journal in
                page(journal, .logFirstOne) { LogFirstOnePage(need: $0, done: {}) }
            },
            RenderCase(
                "needs-verify", seed: .needsDue,
                prepare: { journal in journal.account.consentGivenAt = journal.clock().addingTimeInterval(-86400) }
            ) { journal in
                page(journal, .verifyEmail) { VerifyEmailPage(need: $0, done: {}) }
            },
            RenderCase("needs-key", seed: .needsDue) { journal in
                page(journal, .saveRecoveryKey) { SaveRecoveryKeyPage(need: $0, done: {}) }
            },
            // From Settings › Your data: no Need raised, so no page count and no Later.
            RenderCase("settings-recovery-key") { _ in
                PreviewAccountHost(account: PreviewAccount()) { RecoveryKeyFlow() }
            },
            RenderCase("settings-recovery-key-saved") { journal in
                PreviewAccountHost(account: PreviewAccount(key: RecoveryKeyFacts(savedAt: journal.clock(), text: PreviewAccount.keyText))) { RecoveryKeyFlow() }
            },
            RenderCase("needs-card", seed: .needsDue, prepare: refused) { cards($0) },
            RenderCase("needs-card-neon", seed: .needsDue, theme: .neon, prepare: refused) { cards($0) },
            RenderCase("needs-card-terminal", seed: .needsDue, theme: .terminal, prepare: refused) { cards($0) },
            RenderCase("needs-card-weigh", seed: .mealWeek, prepare: { journal in
                let at = journal.clock().addingTimeInterval(-7 * 86_400)
                await journal.run(WeightLog.self, .init(value: 82.4, unit: .kilograms, at: at))
                journal.dismissOffer()
                try? await Task.sleep(for: .milliseconds(200))
            }) { cards($0) },
        ]
    }

    /// Every Need due, each as Today's card asks it.
    @MainActor static func cards(_ journal: JournalModel) -> some View {
        PreviewAccountHost(account: refusedAccount) {
            ScrollView {
                VStack(spacing: Space.m) {
                    ForEach(journal.needs.needs) { need in
                        NeedAnswers(need: need, more: FlowAction("2 more") {}).card(.needCard)
                    }
                }
                .padding(Space.gutter)
            }
        }
    }

    @MainActor static func refused(_ journal: JournalModel) {
        journal.account.refusedWrites = 2
        journal.account.oldestRefusedAt = journal.clock().addingTimeInterval(-3600)
    }

    static var refusedAccount: PreviewAccount {
        let at = PreviewJournal.now.addingTimeInterval(-3600)
        return PreviewAccount(refused: [
            RefusedChange(
                id: "1", words: Catalogue.refusedWords(action: "entry.log", code: .refusedByServer) ?? "", seenAt: at),
            RefusedChange(
                id: "2", words: Catalogue.refusedWords(action: "habit.edit", code: .missing) ?? "", seenAt: at),
        ])
    }

    /// One Need page as the walk-through shows it, second of three.
    @MainActor static func page<V: View>(
        _ journal: JournalModel, _ kind: NeedKind, account: PreviewAccount = PreviewAccount(),
        @ViewBuilder _ view: @escaping (Need) -> V
    ) -> some View {
        PreviewAccountHost(account: account) {
            if let need = journal.needs.needs.first(where: { $0.kind == kind }) {
                view(need).environment(\.walkThroughStep, WalkThroughStep(page: 1, pages: 3, back: {}, notNow: {}))
            } else {
                Stub(name: "No \(kind.rawValue) Need")
            }
        }
    }
}
