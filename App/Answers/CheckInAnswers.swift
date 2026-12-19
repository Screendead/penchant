import Actions
import Engine
import Foundation
import Wire

/// A check-in answered where it arrives: a notification's button, the Next widget or the Watch.
@MainActor enum CheckInAnswers {
    /// Answered in this process since launch, before the journal's listener shows the record.
    private static var answeredHere: Set<String> = []

    /// The open check-in with its window, else the next one to come, so a surface can switch at `promptedAt` and
    /// `closesAt` without the app running; nil when none is open or drawn.
    static func due(journal: JournalModel, settings: SettingsModel) -> DueCheckIn? {
        guard settings.checkInPace != .off else { return nil }
        let now = journal.clock()
        let answered = answeredIDs(journal)
        let live = CheckInSchedule.moments(journal).filter { !$0.withdrawn && !answered.contains($0.id) }
        let open = live.filter { $0.at <= now && now < closes($0.at) }.max(by: { $0.at < $1.at })
        guard let moment = open ?? live.filter({ $0.at > now }).min(by: { $0.at < $1.at }) else { return nil }
        return DueCheckIn(
            id: moment.id, promptedAt: moment.at.timeIntervalSince1970, closesAt: closes(moment.at).timeIntervalSince1970)
    }

    /// Writes one answer, 0 to 5, sealed in the app's process. The window comes from the phone's own moment, so
    /// an id this phone did not draw, or withdrew, is refused.
    static func answer(promptID: String, answer: Int32, at: Date, journal: JournalModel, app: AppModel) async
        -> SurfaceOutcome
    {
        let closed = SurfaceOutcome(result: .refused, words: "This check-in has closed.", request: nil)
        guard DueCheckIn.answers.contains(answer),
            let moment = CheckInSchedule.moments(journal).first(where: { $0.id == promptID && !$0.withdrawn })
        else { return closed }
        let closesAt = closes(moment.at)
        guard at <= closesAt else { return closed }
        let receipt = await journal.run(
            CheckInAnswer.self,
            .init(promptId: promptID, promptedAt: moment.at, closesAt: closesAt, urge: Int64(answer)), via: .widget)
        guard let receipt else { return SurfaceOutcome(result: .refused, words: "That wasn't saved.", request: nil) }
        guard receipt.outcome == .applied else {
            return SurfaceOutcome(result: .refused, words: receipt.words, request: nil)
        }
        answeredHere.insert(promptID)
        await app.services.notifier.cancel(ids: [promptID])
        return SurfaceOutcome(result: .done, words: receipt.words, request: nil)
    }

    private static func closes(_ moment: Date) -> Date { moment.addingTimeInterval(CheckInSchedule.counts) }

    private static func answeredIDs(_ journal: JournalModel) -> Set<String> {
        answeredHere.union(journal.checkIns.map { CheckInAnswer.promptID(ofRecord: $0.id, person: journal.uid) })
    }
}
