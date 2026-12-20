import Actions
import Engine
import Kit
import Store
import SwiftUI

enum NeedsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            // The launch with three things due: the cover.
            RenderCase("needs", seed: .needsDue) { _ in
                PreviewAccountHost(account: PreviewAccount()) { NeedsWalkThrough() }
            },
            // Inside the walk-through: the check-in, Still there?, and the last page with the one cut Need as
            // "1 more".
            RenderCase("needs-walk-checkin", seed: .needsDue) { _ in
                PreviewAccountHost(account: PreviewAccount()) { NeedsWalkThrough(opensAt: 0) }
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
            RenderCase("needs-card", seed: .needsDue) { _ in
                NeedsCard().padding(Space.gutter).frame(maxHeight: .infinity, alignment: .top).themedBackground()
            },
        ]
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

extension View {
    fileprivate func themedBackground() -> some View { modifier(Backdrop()) }
}

private struct Backdrop: ViewModifier {
    @Environment(\.look) private var look
    func body(content: Content) -> some View { content.background(look.palette.bg.color.ignoresSafeArea()) }
}
