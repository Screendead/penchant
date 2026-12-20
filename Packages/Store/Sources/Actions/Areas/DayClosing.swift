import Foundation
import Store

/// Closing the days since the last open into the coach state's ledger (`training.md` section 8), as the frozen
/// app's `openEdit` closes them. Not an action: no person asks for it, the coach cannot call it, and it keeps no
/// Undo.
public enum DayClosing {
    /// The outbox line's action name. A refusal of it is dropped, not shown: the next open closes again.
    public static let action = "days.close"

    /// What closing finds on the state it was handed: the entries to add, in order, and the new last closed day.
    public struct Found: Sendable {
        public var added: [LedgerEntry]
        public var closedThrough: DayKey

        public init(added: [LedgerEntry], closedThrough: DayKey) {
            self.added = added
            self.closedThrough = closedThrough
        }
    }
}

extension ActionRunner {
    /// Writes what `find` closes on the state as it stands, over the `rev` it read: when another device wrote
    /// first, the state is read again and closed again, so each day is closed by exactly one write. Nothing is
    /// written when no coach state exists, when a newer build wrote it, or when `find` finds nothing. Whatever
    /// `find` returns, a closed day is never reopened, no day from today on is closed, and an entry already in the
    /// ledger, or for a day outside the newly closed span, is never written. Returns whether this write closed days.
    public func closeDays(ctx: ActionContext, _ find: @Sendable (CoachState) -> DayClosing.Found?) async throws -> Bool {
        let yesterday = ctx.today.adding(days: -1)
        for attempt in 0..<3 {
            guard let copy = try await journal.coachState() else { return false }
            let state = copy.state
            guard state.writable, let found = find(state) else { return false }
            let through = state.closedThrough.flatMap { DayKey(parsing: $0) }
            let next = found.closedThrough
            guard next <= yesterday, through.map({ $0 < next }) ?? true else { return false }
            var known = Set(state.ledger.map(\.ref))
            let added = found.added.filter { e in
                guard let day = DayKey(parsing: e.ref.day), day <= next, through.map({ $0 < day }) ?? true else {
                    return false
                }
                return known.insert(e.ref).inserted
            }
            let plaintext: Data
            do {
                plaintext = try CoachState.rewrite(copy.plaintext) { s in
                    s.ledger += added
                    s.closedThrough = next.text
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
}
