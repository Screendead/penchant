import Foundation
import Store
import Synchronization

/// This phone's newest write of each document that only a transaction may change. A transaction never touches the
/// cache, so the live view lays these over what it hears: without them a change waiting for the server, or landed
/// there and not yet heard back, would be on no screen.
final class OwnStates: Sendable {
    private struct Held {
        var landed: [StoreCollection: CoachStateIntent] = [:]
        var watchers: [UUID: @Sendable (StoreCollection) -> Void] = [:]
    }
    private let outbox: Outbox
    private let held = Mutex(Held())

    init(_ outbox: Outbox) { self.outbox = outbox }

    /// Call before the intent leaves the outbox, or for a moment it is in neither.
    func landed(_ intent: CoachStateIntent) { held.withLock { $0.landed[intent.collection] = intent } }

    /// An intent of `c` was added, or taken away without landing.
    func changed(_ c: StoreCollection) {
        for hear in held.withLock({ Array($0.watchers.values) }) { hear(c) }
    }

    private func newest(_ c: StoreCollection) -> CoachStateIntent? {
        outbox.intents().last { $0.collection == c } ?? held.withLock { $0.landed[c] }
    }

    /// `heard`, with the newest write here in place of a copy it is ahead of.
    func over(_ heard: AsyncStream<ReadState<SealedRecord>>, _ c: StoreCollection, sealer: Sealer)
        -> AsyncStream<ReadState<SealedRecord>>
    {
        AsyncStream { continuation in
            let last = Latest()
            let say: @Sendable () -> Void = { [self] in
                last.state.withLock { state in
                    guard let state else { return }
                    continuation.yield(Self.lay(newest(c), over: state, sealer: sealer))
                }
            }
            let id = UUID()
            held.withLock { $0.watchers[id] = { if $0 == c { say() } } }
            let reading = Task {
                for await state in heard {
                    last.state.withLock { $0 = state }
                    say()
                }
                continuation.finish()
            }
            continuation.onTermination = { [self] _ in
                reading.cancel()
                held.withLock { $0.watchers[id] = nil }
            }
        }
    }

    private final class Latest: Sendable { let state = Mutex<ReadState<SealedRecord>?>(nil) }

    private static func lay(_ mine: CoachStateIntent?, over state: ReadState<SealedRecord>, sealer: Sealer) -> ReadState<SealedRecord> {
        guard let mine, case .rows(let rows, let fromCache) = state else { return state }
        let heard = rows.first?.value.document
        let rev: Int64 = if case .int(let r)? = heard?["rev"] { r } else { 0 }
        guard mine.rev > rev else { return state }
        let at = mine.createdAt ?? .epoch
        var data = heard?.data ?? [("ownerID", .string(mine.id)), ("createdAt", .timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds))]
        data.removeAll { ["sealed", "rev"].contains($0.key) }
        data += [("sealed", .bytes(mine.sealed)), ("rev", .int(mine.rev))]
        let record = SealedRecord(mine.collection, document: StoredDocument(id: mine.id, data: data), sealer: sealer)
        return .rows([Row(id: mine.id, value: record, pending: true)], fromCache: fromCache)
    }
}
