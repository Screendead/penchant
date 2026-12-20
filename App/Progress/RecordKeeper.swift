import Actions
import Engine
import Foundation
import Store

/// At each open and each return to the front: the days since the last open closed into the ledger, then the medals
/// and longest run the record finds, stored in the coach state, and each medal this phone's write added put in the
/// conversation. Another device that stored a medal first announces it there.
@MainActor enum RecordKeeper {
    private static var running = false

    static func keep(_ journal: JournalModel, _ conversation: ConversationModel?) async {
        guard !running else { return }
        running = true
        defer { running = false }
        // Every log, never the window: a personal best judged on part of the history would be stored for good.
        let logs = await journal.everySessionLog()
        let days = journal.days, today = journal.today, now = journal.clock()
        // The days since the last open close first, so the record judges the weeks they end. With no training
        // profile nothing closes, as in the frozen app.
        if let profile = journal.trainingProfile {
            let intake = journal.appState.intake
            _ = try? await journal.runner.closeDays(ctx: journal.context(via: .sheet)) { state in
                let planFor = dayPlanFor(profile: profile, logs: logs, weeks: state.weeks, days: days)
                return closingAtOpen(
                    state, planFor: planFor, miss: closingMissCost([state.intake, intake]), now: now, days: days
                ).map { DayClosing.Found(added: $0.added, closedThrough: $0.closedThrough) }
            }
        }
        let facts = logs.map { logFact($0, days: days, today: today) }
        let names = journal.variantNames(in: logs)
        let added = (try? await journal.runner.keepRecord(ctx: journal.context(via: .sheet)) { state in
            let report = recordReport(
                state: state, logs: facts + creditFacts(state, days: days), now: now, days: days,
                nameOf: { variantWords($0, names) })
            return RecordKeeping.Found(
                earned: report.newMedals.map { .init(id: $0.id, atMs: $0.atMs, detail: $0.detail) },
                longestStreak: Int64(report.longestStreak))
        }) ?? []
        guard let conversation else { return }
        for medal in added {
            let id = "medal-\(medal.id)"
            guard !conversation.messages.contains(where: { $0.id == id }) else { continue }
            conversation.append(.coach, [CoachBlock(.medal(id: medal.id, detail: medal.detail))], id: id)
        }
    }
}
