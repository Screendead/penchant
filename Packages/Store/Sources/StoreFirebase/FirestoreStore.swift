@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store

public struct Row<T: Sendable>: Sendable {
    public let id: String
    public let value: T
    /// A local write the server has not acknowledged yet.
    public let pending: Bool
}

public enum ReadState<T: Sendable>: Sendable {
    case rows([Row<T>], fromCache: Bool)
    /// The listener stopped; the screen shows the error, never an empty list.
    case failed(code: Int)
}

public enum SyncState: Equatable, Sendable {
    case idle
    case waiting(Int)
    case refused([Refusal])
}

public struct Receipt: Equatable, Sendable {
    public let line: LedgerLine
}

final class Registration: @unchecked Sendable {
    let registration: ListenerRegistration
    init(_ r: ListenerRegistration) { registration = r }
}

/// Ids a listener has already recorded, so a document that will not open is recorded once per listener.
final class ReportedOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: Set<String> = []

    func first(_ id: String) -> Bool { lock.withLock { seen.insert(id).inserted } }
}

/// The streams a store has handed out, so sign-out can end them all. Once closed, a new stream ends at once.
final class LiveStreams: @unchecked Sendable {
    private let lock = NSLock()
    private var closed = false
    private var finishers: [UUID: @Sendable () -> Void] = [:]

    /// Nil once closed.
    func add(_ finish: @escaping @Sendable () -> Void) -> UUID? {
        lock.withLock {
            guard !closed else { return nil }
            let id = UUID()
            finishers[id] = finish
            return id
        }
    }

    func remove(_ id: UUID) { _ = lock.withLock { finishers.removeValue(forKey: id) } }

    var isClosed: Bool { lock.withLock { closed } }

    func close() {
        let all = lock.withLock {
            closed = true
            defer { finishers = [:] }
            return Array(finishers.values)
        }
        for finish in all { finish() }
    }
}

public enum SignOutError: Error, Equatable, Sendable {
    /// The queue did not empty in time: this many changes would be lost. Ask, then sign out with
    /// `discardUnsynced`.
    case unsynced(Int)
}

/// The store has been torn down; make the next one.
public struct StoreClosed: Error, Equatable, Sendable {}

/// A single answer from whichever of two callbacks comes first.
final class FirstOf<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?
    init(_ c: CheckedContinuation<T, Never>) { continuation = c }
    func resume(_ value: T) {
        let c = lock.withLock { () -> CheckedContinuation<T, Never>? in
            defer { continuation = nil }
            return continuation
        }
        c?.resume(returning: value)
    }
}

/// The store for one signed-in uid. Made once the journal key is ready and torn down on sign-out before the next
/// one is made. Every listener is bounded by `ownerID == uid` and stops if Auth's user stops being `uid`, so one
/// person's rows can never reach another's screen.
public actor FirestoreStore {
    public nonisolated let uid: String
    nonisolated(unsafe) let db: Firestore
    nonisolated(unsafe) let auth: Auth
    nonisolated let sealer: Sealer
    nonisolated let outbox: Outbox
    var waiting: Set<Int64> = []
    /// Documents written since this store was made: an older line for one says nothing about it any more.
    var touched: Set<String> = []
    nonisolated let shown = ShownDocuments()
    var refused: [Refusal] = []
    var observers: [UUID: AsyncStream<SyncState>.Continuation] = [:]
    nonisolated let streams = LiveStreams()
    nonisolated let shelvesHeard = ShelvesHeard()
    nonisolated let ownStates: OwnStates
    /// Coach state callers still waiting on their intent, by its sequence (CoachStateStore.swift).
    var callers: [Int64: Claim] = [:]
    var drain: Task<Void, Never>?
    var drainHeld = false
    var reconnectWatch: Registration?
    var landedLast: [StoreCollection: CoachStateRead] = [:]
    public nonisolated let syncedThrough: SyncedThrough

    /// `deviceFiles` is the sign-in's sealed-file directory, where the synced-through mark is kept; nil keeps it in
    /// memory.
    public init(handles: FirebaseHandles, uid: String, sealer: Sealer, outboxDirectory: URL, deviceFiles: URL? = nil) throws {
        self.uid = uid
        db = handles.firestore
        auth = handles.auth
        self.sealer = sealer
        outbox = try Outbox(directory: outboxDirectory, uid: uid, sealer: sealer)
        ownStates = OwnStates(outbox)
        syncedThrough = SyncedThrough(directory: deviceFiles, uid: uid, sealer: sealer)
    }

    /// The app is in front again: for a moment the server is asked before a list is written back whole, since what
    /// another device did meanwhile has not been heard here.
    public nonisolated func reopened() { shelvesHeard.reopened() }

    // MARK: Reads

    public nonisolated func habits() -> AsyncStream<ReadState<Habit>> {
        let q = db.query(.habits, uid).ordered(.habits)
        return listen(q, .vices) { Habit(id: $0.id, document: $0, opened: $1) }
    }

    /// Entries with `from <= createdAt < to`, oldest first: the activities `ownerID, createdAt` index. A snapshot
    /// the server confirmed (`metadata.isFromCache == false`) moves the synced-through mark.
    public nonisolated func entries(from: Date, to: Date) -> AsyncStream<ReadState<Entry>> {
        let rows = listen(entriesQuery(from: from, to: to), .activities) { Entry(id: $0.id, document: $0, opened: $1) }
        let mark = syncedThrough
        return AsyncStream { continuation in
            let task = Task {
                for await state in rows {
                    if case .rows(_, fromCache: false) = state { mark.confirmed(from: from, to: to) }
                    continuation.yield(state)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Entries with `from <= createdAt < to` as this phone's cache holds them, oldest first, without asking the
    /// server: for a range the synced-through mark covers. Nil when the cache cannot be read.
    public nonisolated func cachedEntries(from: Date, to: Date) async -> [Entry]? {
        let sealer = sealer
        guard let snapshot = try? await entriesQuery(from: from, to: to).getDocuments(source: .cache) else { return nil }
        return snapshot.documents.map { doc in
            let stored = FirestoreCoding.document(doc)
            let opened = DocumentContent.open(stored, collection: StoreCollection.activities.rawValue, sealer: sealer)
            return Entry(id: doc.documentID, document: stored, opened: opened)
        }
    }

    private nonisolated func entriesQuery(from: Date, to: Date) -> Query {
        db.query(.entries, uid)
            .whereField("createdAt", isGreaterThanOrEqualTo: FirebaseFirestore.Timestamp(date: from))
            .whereField("createdAt", isLessThan: FirebaseFirestore.Timestamp(date: to))
            .ordered(.entries)
    }

    /// One page of a habit's entries, newest first, at or before `through`: the activities `viceID, ownerID,
    /// createdAt` descending index. Read once, from the server when it answers and else from this phone's cache,
    /// and the state says which. A page ends at a `createdAt`, so the next asks `through` that and the caller drops
    /// the ids it already holds.
    public nonisolated func habitEntries(habitID: String, through: Store.Timestamp?, limit: Int) async -> ReadState<Entry> {
        var q = db.query(.habitPage, habitID, uid)
        if let through {
            q = q.whereField(
                "createdAt",
                isLessThanOrEqualTo: FirebaseFirestore.Timestamp(seconds: through.seconds, nanoseconds: Int32(through.nanoseconds)))
        }
        q = q.ordered(.habitPage).limit(to: limit)
        let sealer = sealer
        do {
            let snapshot = try await q.getDocuments()
            let rows = snapshot.documents.map { doc -> Row<Entry> in
                let stored = FirestoreCoding.document(doc)
                let opened = DocumentContent.open(stored, collection: StoreCollection.activities.rawValue, sealer: sealer)
                return Row(
                    id: doc.documentID, value: Entry(id: doc.documentID, document: stored, opened: opened),
                    pending: doc.metadata.hasPendingWrites)
            }
            return .rows(rows, fromCache: snapshot.metadata.isFromCache)
        } catch {
            let code = (error as NSError).code
            Diag.event(.readFailed, ["collection": .reason(StoreCollection.activities.rawValue), "code": .int(code)])
            return .failed(code: code)
        }
    }

    /// Day notes are listened whole, by `ownerID` alone, as today.
    public nonisolated func dayNotes() -> AsyncStream<ReadState<DayNote>> {
        let q = db.collection(StoreCollection.dayNotes.rawValue).whereField("ownerID", isEqualTo: uid)
        return listen(q, .dayNotes) { DayNote(id: $0.id, document: $0, opened: $1) }
    }

    /// A born-sealed collection's records, oldest first. `from` bounds the listen where the collection has the
    /// `ownerID` ascending, `createdAt` descending index (`QueryShape.newestFirst`), read in the index's own order
    /// and turned round here; the others are listened whole by owner, as day notes, and cut here.
    public nonisolated func records(_ c: StoreCollection, from: Date) -> AsyncStream<ReadState<SealedRecord>> {
        let sealer = sealer
        var q = db.collection(c.rawValue).whereField("ownerID", isEqualTo: uid)
        let indexed = QueryShape.newestFirst.contains(c)
        if indexed {
            q = db.query(.since(c), uid)
                .whereField("createdAt", isGreaterThanOrEqualTo: FirebaseFirestore.Timestamp(date: from))
                .ordered(.since(c))
        }
        let heard = listen(q, c, { d, _ in SealedRecord(c, document: d, sealer: sealer) }) { rows in
            indexed
                ? rows.reversed()
                : rows.filter { $0.value.createdAt.date >= from }.sorted {
                    ($0.value.createdAt.seconds, $0.id) < ($1.value.createdAt.seconds, $1.id)
                }
        }
        return c.revChecked ? ownStates.over(heard, c, sealer: sealer) : heard
    }

    /// A failed listen yields `.failed` and is added again after a backoff, so a query the server refuses for a
    /// while (a missing index, a dropped connection) recovers on its own; the stream ends only when its reader stops,
    /// the store closes or Auth's user changes.
    nonisolated func listen<T: Sendable>(
        _ query: Query, _ c: StoreCollection, _ make: @escaping @Sendable (StoredDocument, JSONObject?) -> T,
        cut: @escaping @Sendable ([Row<T>]) -> [Row<T>] = { $0 }
    ) -> AsyncStream<ReadState<T>> {
        let uid = uid
        let sealer = sealer
        nonisolated(unsafe) let auth = auth
        let streams = streams
        return AsyncStream { continuation in
            guard let id = streams.add({ continuation.finish() }) else {
                continuation.finish()
                return
            }
            let unopened = ReportedOnce()
            let shown = shown
            let live = OpenedListen(
                c.rawValue, alive: { auth.currentUser?.uid == uid }, ended: { continuation.finish() },
                add: { query.listenRaw($0) },
                open: { stored -> T in
                    // A born-sealed record opens its own envelope (`SealedRecord`).
                    let opened = c.bornSealed ? nil : DocumentContent.open(stored, collection: c.rawValue, sealer: sealer)
                    let value = make(stored, opened)
                    let locked = (value as? SealedRecord)?.locked ?? (stored["sealed"] != nil && opened == nil)
                    if locked, unopened.first(stored.id) {
                        Diag.event(.sealedOpenFailed, ["collection": .reason(c.rawValue), "id": .id(checking: stored.id)])
                    }
                    return value
                },
                holds: { shown.hold($0, c, by: id) },
                hear: { state in
                    switch state {
                    case .rows(let rows, let fromCache):
                        if !fromCache { shown.server(c, answered: id) }
                        continuation.yield(.rows(cut(rows), fromCache: fromCache))
                    case .failed: continuation.yield(state)
                    }
                })
            continuation.onTermination = { _ in
                live.stop()
                shown.drop(c, by: id)
                streams.remove(id)
            }
        }
    }

    /// The writes issued and not yet seen settled.
    public nonisolated func ledger() -> [LedgerLine] { outbox.lines() }

    // MARK: Writes

    /// Queues `write` and returns once it is durable here: the ledger line on disk and the write in Firestore's
    /// queue. It never waits for the server, so it returns at once offline. A refusal arrives on `sync()`.
    @discardableResult
    package func apply(_ write: DocumentWrite, action: String) throws -> Receipt { try apply([write], action: action)[0] }

    /// Queues `writes` as one batch: the server takes all of them or none. A line that cannot be written here leaves
    /// none of them behind and nothing sent. The rules judge a batch's writes against the documents as they were
    /// before it, so with a document written twice (an answer replaced: delete, then create) each write is its own.
    @discardableResult
    package func apply(_ writes: [DocumentWrite], action: String) throws -> [Receipt] {
        guard !streams.isClosed else { throw StoreClosed() }
        guard writes.allSatisfy({ CollectionTable.violations($0).isEmpty && owned($0) }) else { throw WriteRefusal.badShape }
        var lines: [LedgerLine] = []
        do {
            for write in writes {
                lines.append(try outbox.append(write, action: action, replacing: shown.document(write.collection, write.id)))
            }
        } catch {
            for line in lines { outbox.remove(line.sequence) }
            throw error
        }
        waiting.formUnion(lines.map(\.sequence))
        touched.formUnion(lines.map(\.path))
        let pairs = Array(zip(writes, lines))
        for group in Set(lines.map(\.path)).count == lines.count ? [pairs] : pairs.map({ [$0] }) {
            let batch = db.batch()
            for (write, _) in group {
                let doc = db.collection(write.collection.rawValue).document(write.id)
                switch write.op {
                case .create: batch.setData(FirestoreCoding.data(write), forDocument: doc)
                case .update: batch.updateData(FirestoreCoding.data(write), forDocument: doc)
                case .delete: batch.deleteDocument(doc)
                }
            }
            let settling = group.map(\.1)
            batch.commit { [weak self] error in
                let code = (error as NSError?)?.code
                Task { await self?.settled(settling, errorCode: code) }
            }
        }
        publish()
        return lines.map(Receipt.init(line:))
    }

    nonisolated func owned(_ w: DocumentWrite) -> Bool {
        switch w.collection {
        case .keys: w.id == uid
        default: w.op != .create || w["ownerID"] == .value(.string(uid))
        }
    }

    /// One batch is one change to the person, so a refused one is told once.
    func settled(_ lines: [LedgerLine], errorCode: Int?) {
        for (i, line) in lines.enumerated() {
            waiting.remove(line.sequence)
            guard let errorCode else {
                outbox.remove(line.sequence)
                continue
            }
            // Not a definite answer: the line stays for the next reconcile.
            guard let code = Self.refusal(errorCode) else { continue }
            outbox.remove(line.sequence)
            if i == 0 { refuse(Refusal(line: line, code: code)) }
        }
        publish()
    }

    /// The refusal an error on a write means; nil for one Firestore sends the write again after, as its own list has it
    /// (`IsPermanentWriteError`).
    static func refusal(_ code: Int) -> RefusalCode? {
        switch FirestoreErrorCode.Code(rawValue: code) {
        case .notFound: .missing
        case .invalidArgument, .alreadyExists, .permissionDenied, .failedPrecondition, .outOfRange, .unimplemented, .dataLoss:
            .refusedByServer
        default: nil
        }
    }

    /// At launch: lines left by an earlier run whose write settled while the app was not running. Waits for the
    /// queue, then reads each document from the server with the id-bounded owner query (a `get` of a missing document is
    /// denied): a create that is not there, a delete that still is and an update whose document holds what it held
    /// before are refusals. An update of a document this phone neither showed nor read cannot be told, and its line is
    /// dropped.
    public func reconcile() async {
        guard !streams.isClosed else { return }
        await drainCoachState()
        let lines = outbox.lines().filter { !waiting.contains($0.sequence) }
        guard !lines.isEmpty else { return }
        do { try await db.waitForPendingWrites() } catch { return }
        for (i, line) in lines.enumerated() {
            // What a later write left there (log, then Undo) says nothing about this one.
            let superseded = touched.contains(line.path) || lines[(i + 1)...].contains { $0.path == line.path }
            let telling = line.op != .update || line.replaced != nil
            guard line.collection != .keys, telling, !superseded else {
                outbox.remove(line.sequence)
                continue
            }
            let query = db.collection(line.collection.rawValue).whereField("ownerID", isEqualTo: uid)
                .order(by: FieldPath.documentID()).start(at: [line.id]).end(at: [line.id])
            // No answer from the server: the line stays for the next reconcile.
            guard let found = try? await query.getDocuments(source: .server) else { continue }
            let stored = found.documents.first.map(FirestoreCoding.document)
            let landed =
                switch line.op {
                case .create: stored != nil
                case .delete: stored == nil
                case .update: stored.map { line.replaced?.stillThere(in: $0) == false } ?? false
                }
            // Written again while the server was asked.
            if !landed, !touched.contains(line.path) {
                refuse(Refusal(line: line, code: line.op == .update && stored == nil ? .missing : .notLanded))
            }
            outbox.remove(line.sequence)
        }
        publish()
    }

    func refuse(_ r: Refusal) {
        refused.append(r)
        Diag.event(
            .writeRejected,
            [
                "collection": .reason(r.line.collection.rawValue), "id": .id(checking: r.line.id),
                "op": .reason(r.line.op.rawValue), "code": .reason(r.code.rawValue),
                "action": .reason(checking: r.line.action),
            ])
    }

    /// The person fixed or dismissed a refused change.
    public func dismiss(_ r: Refusal) {
        refused.removeAll { $0 == r }
        publish()
    }

    public var state: SyncState {
        if !refused.isEmpty { return .refused(refused) }
        return waiting.isEmpty ? .idle : .waiting(waiting.count)
    }

    public func sync() -> AsyncStream<SyncState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<SyncState>.makeStream(bufferingPolicy: .bufferingNewest(1))
        observers[id] = continuation
        continuation.yield(state)
        continuation.onTermination = { _ in Task { await self.drop(id) } }
        return stream
    }

    func drop(_ id: UUID) { observers[id] = nil }

    func publish() {
        let s = state
        for c in observers.values { c.yield(s) }
    }

    // MARK: Sign-out

    /// Sign-out, after the person confirmed. Waits up to `wait` for Firestore's queue; if it has not emptied, throws
    /// `unsynced` with the ledger's count unless `discardUnsynced`. Then ends every stream, signs out, ends Firestore
    /// and clears its cache, and deletes the outbox and `deviceFiles` (every sealed device file). The device files
    /// go even if the cache clear fails. The keychain item stays: only erase removes it. The caller drops this
    /// store, which releases the key it holds; nothing else here keeps one. Returns whether the cache was cleared.
    @discardableResult
    public func signOut(deviceFiles: URL, discardUnsynced: Bool = false, wait: Duration = .seconds(5))
        async throws(SignOutError) -> Bool
    {
        if !discardUnsynced, !streams.isClosed {
            let drained = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                let first = FirstOf(c)
                // The async form of waitForPendingWrites ignores cancellation, so it would outlast the timeout.
                db.waitForPendingWrites { error in first.resume(error == nil) }
                Task {
                    try? await Task.sleep(for: wait)
                    first.resume(false)
                }
            }
            // A coach state intent is not in Firestore's queue, so an empty queue does not cover it.
            let intents = outbox.intents().count
            // Firestore's queue also holds writes with no line here: the household summary, a household plan's ticks,
            // the consent. Not empty means at least one change, whatever the lines say.
            if !drained || intents > 0 { throw .unsynced(max(1, outbox.lines().count + intents)) }
        }
        streams.close()
        reconnectWatch?.registration.remove()
        reconnectWatch = nil
        landedLast = [:]
        for c in observers.values { c.finish() }
        observers = [:]
        try? auth.signOut()
        var cleared = false
        do {
            EndedFirestores.end(db)
            try await db.terminate()
            try await db.clearPersistence()
            cleared = true
        } catch {}
        try? outbox.erase()
        try? FileManager.default.removeItem(at: deviceFiles)
        waiting = []
        refused = []
        return cleared
    }
}

/// The stored documents the open listens hold, and the last few read for an action's checks, for the outbox to say
/// what an update replaced.
final class ShownDocuments: @unchecked Sendable {
    private let lock = NSLock()
    private var held: [StoreCollection: [UUID: [String: StoredDocument]]] = [:]
    private var answered: [StoreCollection: Set<UUID>] = [:]
    /// Newest last. An action reads its record just before it writes, so a few are enough.
    private var read: [(collection: StoreCollection, document: StoredDocument)] = []

    func hold(_ documents: [String: StoredDocument], _ c: StoreCollection, by listen: UUID) {
        lock.withLock { held[c, default: [:]][listen] = documents }
    }

    func drop(_ c: StoreCollection, by listen: UUID) {
        lock.withLock {
            held[c]?[listen] = nil
            answered[c]?.remove(listen)
        }
    }

    func server(_ c: StoreCollection, answered listen: UUID) {
        lock.withLock { _ = answered[c, default: []].insert(listen) }
    }

    /// Another device's write came first and has not been heard here: the server is asked until one is.
    func doubt(_ c: StoreCollection) { lock.withLock { answered[c] = nil } }

    /// An open listen has the server's answer for `c`, so this phone's copy is as fresh as its connection allows.
    func isCurrent(_ c: StoreCollection) -> Bool { lock.withLock { answered[c]?.isEmpty == false } }

    func note(_ document: StoredDocument, _ c: StoreCollection) {
        lock.withLock {
            read.removeAll { $0.collection == c && $0.document.id == document.id }
            read.append((c, document))
            if read.count > 16 { read.removeFirst() }
        }
    }

    func document(_ c: StoreCollection, _ id: String) -> StoredDocument? {
        lock.withLock {
            held[c]?.values.lazy.compactMap { $0[id] }.first
                ?? read.last { $0.collection == c && $0.document.id == id }?.document
        }
    }
}
