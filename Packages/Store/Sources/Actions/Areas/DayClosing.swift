import Foundation
import Store

/// Closing the days since the last open into the coach state's ledger (`training.md` section 8), as the frozen
/// app's `openEdit` closes them. Not an action: no person asks for it, the coach cannot call it, and it keeps no
/// Undo.
public enum DayClosing {
    /// The outbox line's action name. A refusal of it is dropped, not shown: the next open closes again.
    public static let action = "days.close"

    /// What closing finds on the state it was handed: the entries to add, in order, and the new last closed day
    /// (nil: no day closes); the sessions whose logs now hold their served snapshot, which the ledger then drops;
    /// the commitments with those now met or past due settled (nil: none settles); and what Health recorded, of which the
    /// state takes the workouts it does not hold.
    public struct Found: Sendable {
        public var added: [LedgerEntry]
        public var closedThrough: DayKey?
        public var served: Set<SessionRef>
        public var commitments: [CoachState.Commitment]?
        public var workouts: [HealthWorkout]

        public init(
            added: [LedgerEntry], closedThrough: DayKey?, served: Set<SessionRef> = [],
            commitments: [CoachState.Commitment]? = nil, workouts: [HealthWorkout] = []
        ) {
            self.added = added
            self.closedThrough = closedThrough
            self.served = served
            self.commitments = commitments
            self.workouts = workouts
        }
    }
}

extension ActionRunner {
    /// Writes what `find` closes and settles on the state as it stands, over the `rev` it read: when another device
    /// wrote first, the state is read again and closed again, so each day is closed by exactly one write. Nothing is
    /// written when no coach state exists, when a newer build wrote it, or when nothing changes. Whatever `find`
    /// returns, a closed day is never reopened, no day from today on is closed, an entry already in the ledger, or
    /// for a day outside the newly closed span, is never written, pruning only drops snapshots, and a commitment only
    /// goes from open to kept or broken. Returns whether this write changed the state.
    public func closeDays(ctx: ActionContext, _ find: @Sendable (CoachState) -> DayClosing.Found?) async throws -> Bool {
        let yesterday = ctx.today.adding(days: -1)
        for attempt in 0..<3 {
            guard let copy = try await journal.coachState() else { return false }
            let state = copy.state
            guard state.writable, let found = find(state) else { return false }
            let through = state.closedThrough.flatMap { DayKey(parsing: $0) }
            var closedThrough = through
            var ledger = state.ledger
            if let next = found.closedThrough, next <= yesterday, through.map({ $0 < next }) ?? true {
                closedThrough = next
                var known = Set(ledger.map(\.ref))
                ledger += found.added.filter { e in
                    guard let day = DayKey(parsing: e.ref.day), day <= next, through.map({ $0 < day }) ?? true else {
                        return false
                    }
                    return known.insert(e.ref).inserted
                }
            }
            for i in ledger.indices where ledger[i].snapshot != nil && found.served.contains(ledger[i].ref) {
                ledger[i].snapshot = nil
            }
            let commitments = found.commitments.map { Self.settling(state.commitments, to: $0) } ?? state.commitments
            let recorded = state.recording(found.workouts)
            guard closedThrough != through || ledger != state.ledger || commitments != state.commitments || recorded.workouts != state.workouts else {
                return false
            }
            let plaintext: Data
            do {
                plaintext = try CoachState.rewrite(copy.plaintext) { s in
                    s.ledger = ledger
                    s.closedThrough = closedThrough?.text
                    s.commitments = commitments
                    s.workouts = recorded.workouts
                    s.nextWorkout = recorded.nextWorkout
                }
            } catch {
                return false
            }
            let write = try Writes.coachState(
                uid: ctx.person, plaintext: plaintext, rev: copy.rev + 1, createdAt: ctx.now, sealer: sealer)
            do {
                try await journal.applyCoachState(write, basedOn: copy.rev, action: DayClosing.action)
                return true
            } catch CoachStateWriteError.stale where attempt < 2 {
                continue
            }
        }
        return false
    }

    /// `stored` with each open commitment that `found` settles, by id, taking only its status, progress and day.
    static func settling(_ stored: [CoachState.Commitment], to found: [CoachState.Commitment])
        -> [CoachState.Commitment]
    {
        let byID = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return stored.map { c in
            guard c.status == .open, let f = byID[c.id], f.status != .open else { return c }
            var settled = c
            settled.status = f.status
            settled.have = f.have
            settled.settledOn = f.settledOn ?? c.by
            return settled
        }
    }
}
