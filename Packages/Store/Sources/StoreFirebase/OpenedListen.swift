@preconcurrency import FirebaseFirestore
import Foundation
import Store

struct RawDoc: Sendable {
    let stored: StoredDocument
    let pending: Bool
}

enum RawSnapshot: Sendable {
    /// The documents are read out of the SDK's objects by whoever opens them, so the callback queue, which is the main
    /// one, does none of it.
    case rows(@Sendable () -> [RawDoc], fromCache: Bool)
    case failed(Int)
}

extension Query {
    func listenRaw(_ hear: @escaping @Sendable (RawSnapshot) -> Void) -> ListenerRegistration {
        addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
            guard let snapshot else { return hear(.failed((error as NSError?)?.code ?? -1)) }
            let docs = snapshot.documents
            hear(
                .rows(
                    { docs.map { RawDoc(stored: FirestoreCoding.document($0), pending: $0.metadata.hasPendingWrites) } },
                    fromCache: snapshot.metadata.isFromCache))
        }
    }
}

extension DocumentReference {
    /// One document as a query of one, empty when it does not exist.
    func listenRaw(_ hear: @escaping @Sendable (RawSnapshot) -> Void) -> ListenerRegistration {
        addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
            guard let snapshot else { return hear(.failed((error as NSError?)?.code ?? -1)) }
            hear(
                .rows(
                    { snapshot.exists ? [RawDoc(stored: FirestoreCoding.document(snapshot), pending: snapshot.metadata.hasPendingWrites)] : [] },
                    fromCache: snapshot.metadata.isFromCache))
        }
    }
}

/// One query's listener, added again after each failure: 1 s, doubling to a minute, back to 1 s once the server
/// answers. A re-added listener may answer from the cache before it fails again, so only the server resets it.
final class RetryingListener: @unchecked Sendable {
    private let lock = NSLock()
    private let delay: @Sendable (_ failures: Int) -> Double
    private var add: (@Sendable () -> ListenerRegistration)?
    private var registration: ListenerRegistration?
    private var stopped = false
    private var failures = 0

    init(delay: @escaping @Sendable (Int) -> Double = RetryingListener.wait) { self.delay = delay }

    static func wait(after failures: Int) -> Double { min(60, pow(2, Double(failures - 1))) }

    func begin(_ add: @escaping @Sendable () -> ListenerRegistration) {
        lock.withLock { self.add = add }
        attach()
    }

    private func attach() {
        guard let add = lock.withLock({ stopped ? nil : add }) else { return }
        let r = add()
        let late = lock.withLock { () -> Bool in
            if stopped { return true }
            registration = r
            return false
        }
        if late { r.remove() }
    }

    func failed() {
        let wait = lock.withLock { () -> Double? in
            registration?.remove()
            registration = nil
            guard !stopped else { return nil }
            failures += 1
            return delay(failures)
        }
        guard let wait else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + wait) { [weak self] in self?.attach() }
    }

    func heard() { lock.withLock { failures = 0 } }

    func stop() {
        let r = lock.withLock { () -> ListenerRegistration? in
            stopped = true
            add = nil
            defer { registration = nil }
            return registration
        }
        r?.remove()
    }
}

/// A listen's documents as last opened. One whose stored fields are the same is not opened again, so a snapshot that
/// only says the server has a write opens nothing. The iOS SDK gives a document no update time to go by.
struct OpenedDocs<T: Sendable> {
    private var held: [String: (stored: StoredDocument, value: T)] = [:]
    var stored: [String: StoredDocument] { held.mapValues(\.stored) }

    mutating func rows(_ docs: [RawDoc], open: (StoredDocument) -> T) -> [Row<T>] {
        var next: [String: (stored: StoredDocument, value: T)] = [:]
        next.reserveCapacity(docs.count)
        let rows = docs.map { doc -> Row<T> in
            let had = held[doc.stored.id]
            let value = had.flatMap { $0.stored == doc.stored ? $0.value : nil } ?? open(doc.stored)
            next[doc.stored.id] = (doc.stored, value)
            return Row(id: doc.stored.id, value: value, pending: doc.pending)
        }
        held = next
        return rows
    }
}

/// The one way the store listens: added again after each refusal, which its reader is told of, with the documents read
/// and opened off the callback queue, in arrival order, and only when they changed.
final class OpenedListen: Sendable {
    private let live: RetryingListener
    private let feed: AsyncStream<RawSnapshot>.Continuation
    private let opener: Task<Void, Never>

    /// `alive` false (Auth's user changed) ends the listen and calls `ended`.
    init<T: Sendable>(
        _ name: String, alive: @escaping @Sendable () -> Bool, ended: @escaping @Sendable () -> Void = {},
        retry: RetryingListener = RetryingListener(),
        add: @escaping @Sendable (@escaping @Sendable (RawSnapshot) -> Void) -> ListenerRegistration,
        open: @escaping @Sendable (StoredDocument) -> T, holds: (@Sendable ([String: StoredDocument]) -> Void)? = nil,
        hear: @escaping @Sendable (ReadState<T>) -> Void
    ) {
        let (raw, feed) = AsyncStream<RawSnapshot>.makeStream()
        self.feed = feed
        live = retry
        opener = Task.detached {
            var held = OpenedDocs<T>()
            for await snapshot in raw {
                switch snapshot {
                case .failed(let code): hear(.failed(code: code))
                case .rows(let docs, let fromCache):
                    let rows = held.rows(docs(), open: open)
                    holds?(held.stored)
                    hear(.rows(rows, fromCache: fromCache))
                }
            }
        }
        let reported = ReportedOnce()
        retry.begin {
            add { snapshot in
                guard alive() else { return ended() }
                switch snapshot {
                case .failed(let code):
                    if reported.first("\(code)") {
                        Diag.event(.readFailed, ["collection": .reason(checking: name), "code": .int(code)])
                    }
                    retry.failed()
                case .rows(_, let fromCache):
                    if !fromCache { retry.heard() }
                }
                feed.yield(snapshot)
            }
        }
    }

    func stop() {
        live.stop()
        feed.finish()
        opener.cancel()
    }
}
