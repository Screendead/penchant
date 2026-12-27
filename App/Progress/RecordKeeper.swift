import Actions
import Engine
import Foundation
import Store

/// At each open, each return to the front, each midnight while open and before each coach turn: the days since the
/// last open closed into the ledger, served snapshots dropped and due commitments settled, then the medals and
/// longest run the record finds, stored in the coach state, and each medal this phone's write added put in the
/// conversation. Another device that stored a medal first announces it there.
@MainActor enum RecordKeeper {
    private static var inFlight: Task<Void, Never>?

    /// Joins a keeping already running rather than starting a second.
    static func keep(_ journal: JournalModel, _ conversation: ConversationModel?) async {
        if let inFlight { return await inFlight.value }
        let task = Task { await run(journal, conversation) }
        inFlight = task
        await task.value
        if inFlight == task { inFlight = nil }
    }

    /// Before a coach turn, so what it is told is owed is true: waits for a keeping already running, keeps again,
    /// and waits for the journal to show what that wrote, within `turnWait` in all. Nothing to do without a training
    /// profile.
    static func beforeTurn(_ journal: JournalModel, _ conversation: ConversationModel?) async {
        guard journal.trainingProfile != nil else { return }
        let work = Task { @MainActor in
            if let inFlight { await inFlight.value }
            await keep(journal, conversation)
            guard let stored = try? await journal.runner.journal.coachState() else { return }
            let rev = CoachState.decode(stored.plaintext).rev
            while journal.coachState.rev < rev, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        let gate = WaitGate()
        Task { @MainActor in
            await work.value
            gate.open()
        }
        Task { @MainActor in
            try? await Task.sleep(for: turnWait)
            work.cancel()
            gate.open()
        }
        await gate.wait()
    }

    static let turnWait = Duration.seconds(5)

    /// Keeps again just after each midnight while the app is open, until cancelled.
    static func midnights(_ journal: JournalModel, _ conversation: ConversationModel?) -> Task<Void, Never> {
        Task { @MainActor in
            while !Task.isCancelled {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = journal.timeZone
                let now = journal.clock()
                guard
                    let midnight = calendar.nextDate(
                        after: now, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime)
                else { return }
                try? await Task.sleep(for: .seconds(max(0, midnight.timeIntervalSince(now)) + 1))
                guard !Task.isCancelled else { return }
                await keep(journal, conversation)
            }
        }
    }

    private static func run(_ journal: JournalModel, _ conversation: ConversationModel?) async {
        // Every log, never the window: a personal best judged on part of the history would be stored for good.
        let logs = await journal.everySessionLog()
        let days = journal.days, today = journal.today, now = journal.clock()
        // The days since the last open close first, so the record judges the weeks they end. With no training
        // profile nothing closes, as in the frozen app.
        if let profile = journal.trainingProfile {
            let intake = journal.appState.intake
            let served = servedRefs(logs)
            let trained = logs.filter { !$0.isSnack }.map { logFact($0, days: days, today: today) }
            let workouts = await journal.healthWorkouts?(workoutsSince(journal.coachState, now: now, days: days)) ?? []
            _ = try? await journal.runner.closeDays(ctx: journal.context(via: .sheet)) { state in
                let state = state.recording(workouts)
                let planFor = dayPlanFor(profile: profile, logs: logs, weeks: state.weeks, days: days)
                let closed = closingAtOpen(
                    state, planFor: planFor, miss: closingMissCost([state.intake, intake]), now: now, days: days)
                return DayClosing.Found(
                    added: closed?.added ?? [], closedThrough: closed?.closedThrough, served: served,
                    commitments: settleCommitments(state, trained, now: now, days: days), workouts: workouts)
            }
        }
        let facts = logs.map { logFact($0, days: days, today: today) }
        let names = journal.variantNames(in: logs)
        let km = await journal.workoutKm()
        let added = (try? await journal.runner.keepRecord(ctx: journal.context(via: .sheet)) { state in
            let report = recordReport(
                state: state, logs: facts + creditFacts(state, days: days), now: now, days: days, workoutKm: km,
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

/// Opens once, for the first of two racing tasks.
/// Opened once, whichever of those it was given to comes first; `wait` returns then.
@MainActor final class WaitGate {
    private var opened = false
    private var waiting: CheckedContinuation<Void, Never>?

    func open() {
        guard !opened else { return }
        opened = true
        waiting?.resume()
        waiting = nil
    }

    func wait() async {
        if opened { return }
        await withCheckedContinuation { waiting = $0 }
    }
}
