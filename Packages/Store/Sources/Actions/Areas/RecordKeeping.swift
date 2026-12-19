import Foundation
import Store

/// The record the device derives at each open (`training.md` section 8): new medals and the longest run of weeks
/// kept, stored in `coachState` as the frozen app's `openEdit` stores them. Not an action: no person asks for it,
/// the coach cannot call it, and it keeps no Undo.
public enum RecordKeeping {
    /// The outbox line's action name. A refusal of it is dropped, not shown: the next open derives it again.
    public static let action = "record.keep"

    /// What the device found at this open: `earned` is judged against the state each attempt reads.
    public struct Found: Sendable {
        /// The medals earned so far, in the order earned; those the state already holds are skipped.
        public var earned: [CoachState.MedalAward]
        public var longestStreak: Int64

        public init(earned: [CoachState.MedalAward], longestStreak: Int64) {
            self.earned = earned
            self.longestStreak = longestStreak
        }
    }
}

extension ActionRunner {
    /// Stores what `find` reads off the state as it stands, written over the `rev` it read: when another device
    /// wrote first, the state is read again and judged again, so a medal is added by exactly one write. Returns
    /// the medals this write added, which only its caller announces. Nothing is written when nothing is new, when
    /// no coach state exists yet, or when a newer build wrote it. `bestLevel` is the frozen app's alone.
    public func keepRecord(ctx: ActionContext, _ find: @Sendable (CoachState) -> RecordKeeping.Found) async throws
        -> [CoachState.MedalAward]
    {
        for attempt in 0..<3 {
            guard let copy = try await journal.coachState() else { return [] }
            let state = copy.state
            guard state.writable else { return [] }
            let found = find(state)
            var held = Set(state.medals.map(\.id))
            let added = found.earned.filter { Medals.known($0.id) && held.insert($0.id).inserted }
            let longest = max(state.longestStreak, min(found.longestStreak, 10000))
            guard !added.isEmpty || longest != state.longestStreak else { return [] }
            let plaintext: Data
            do {
                plaintext = try CoachState.rewrite(copy.plaintext) { s in
                    s.medals += added
                    s.longestStreak = longest
                }
            } catch {
                return []
            }
            let write = try Writes.coachState(
                uid: ctx.person, plaintext: plaintext, rev: copy.rev + 1, createdAt: ctx.now, sealer: sealer)
            do {
                try await journal.applyCoachState(write, basedOn: copy.rev, action: RecordKeeping.action)
                return added
            } catch CoachStateWriteError.stale where attempt < 2 {
                continue
            }
        }
        return []
    }
}
