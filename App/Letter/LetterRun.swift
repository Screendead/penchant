import CoachPhone
import Engine
import Foundation
import Observation
import Store
import UIKit

/// The letter being written, held outside its flow so leaving the flow lets it carry on (`coach-brain.md` 12). It
/// keeps the objects of the account that sent it, so a letter is saved to that account even if another signs in.
/// One letter at a time on this phone.
@MainActor @Observable final class LetterRun {
    enum End: Equatable {
        case saved(id: String)
        case failed(words: String, left: [LeftOut])
    }

    static private(set) var current: LetterRun?

    static let notificationID = "letter-ready"
    static let readyTitle = "Your letter is ready"

    /// The running letter of the account `uid`, or its end while its flow has yet to show it.
    static func of(_ uid: String) -> LetterRun? { current?.uid == uid ? current : nil }

    let uid: String
    let turn = LongTurn(.letter)
    /// The first day the letter covers, for the working page's eyebrow.
    let from: DayKey
    private(set) var end: End?
    /// True while the letter's flow is on screen; a letter that lands without it goes to the thread.
    var watched = true

    @ObservationIgnored private var background = UIBackgroundTaskIdentifier.invalid

    private init(uid: String, from: DayKey) {
        self.uid = uid
        self.from = from
    }

    /// Starts the letter unless one is running. The gates have been passed and `part` checked against the consent.
    @discardableResult
    static func start(
        payload: LetterPayload, part: AttachedPart, coach: CoachCenter, context: PhoneTierContext, patterns: PatternsModel,
        conversation: ConversationModel
    ) -> LetterRun? {
        if let current, current.turn.running { return nil }
        let run = LetterRun(uid: context.journal.uid, from: payload.from)
        current = run
        run.background = UIApplication.shared.beginBackgroundTask(withName: "letter") { [weak run] in
            MainActor.assumeIsolated { run?.giveBackTime() }
        }
        Task {
            let outcome = await run.turn.run(coach: coach, context: context, parts: ["letter": part])
            await run.finish(outcome, payload: payload, context: context, patterns: patterns, conversation: conversation)
        }
        return run
    }

    /// The flow has shown the end, or the person stopped it.
    func dismiss() {
        if Self.current === self { Self.current = nil }
    }

    private func finish(
        _ outcome: TurnOutcome?, payload: LetterPayload, context: PhoneTierContext, patterns: PatternsModel,
        conversation: ConversationModel
    ) async {
        defer { giveBackTime() }
        let journal = context.journal
        guard let outcome else {
            dismiss()
            return
        }
        let away = !watched || UIApplication.shared.applicationState != .active
        guard outcome.reason == .ok, let reply = LetterReply(outcome.reply) else {
            let ended = End.failed(words: LetterWords.failure(outcome.reason), left: LeftOut.list(outcome.withheld))
            if watched {
                end = ended
            } else {
                conversation.append(.coach, [CoachBlock(.notice(LetterWords.failure(outcome.reason)))], answeredBy: .claude(.letter))
                dismiss()
            }
            return
        }
        let letter = SavedLetter(
            id: UUID().uuidString, writtenAtMs: Self.ms(journal.clock()),
            fromMs: Self.ms(journal.days.start(of: payload.from)), toMs: Self.ms(journal.days.start(of: payload.to)),
            shortened: payload.shortened, counts: payload.counts, sections: reply.sections, toTest: reply.toTest,
            withheld: Int64(reply.left.count))
        patterns.saveLetter(letter, left: reply.left, journal: journal)
        if watched { end = .saved(id: letter.id) } else { dismiss() }
        guard away else { return }
        conversation.append(.coach, [CoachBlock(.pattern(.letter(id: letter.id)))], answeredBy: .claude(.letter))
        conversation.unseenReply = true
        guard UIApplication.shared.applicationState != .active else { return }
        let note = PlannedNotification(
            id: Self.notificationID, kind: .replyReady, fireAt: journal.clock().addingTimeInterval(2), title: Self.readyTitle,
            body: "")
        _ = await journal.notifier.scheduleWithinBudget(note, days: journal.days)
    }

    private func giveBackTime() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }

    static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
}
