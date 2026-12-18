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
    var refused: [Refusal] = []
    var observers: [UUID: AsyncStream<SyncState>.Continuation] = [:]

    public init(handles: FirebaseHandles, uid: String, sealer: Sealer, outboxDirectory: URL) throws {
        self.uid = uid
        db = handles.firestore
        auth = handles.auth
        self.sealer = sealer
        outbox = try Outbox(directory: outboxDirectory, uid: uid, sealer: sealer)
    }

    // MARK: Reads

    public nonisolated func habits() -> AsyncStream<ReadState<Habit>> {
        let q = db.collection(StoreCollection.vices.rawValue).whereField("ownerID", isEqualTo: uid)
            .order(by: "createdAt")
        return listen(q, .vices) { Habit(id: $0.id, document: $0, opened: $1) }
    }

    /// Entries with `from <= createdAt < to`, oldest first: the activities `ownerID, createdAt` index.
    public nonisolated func entries(from: Date, to: Date) -> AsyncStream<ReadState<Entry>> {
        let q = db.collection(StoreCollection.activities.rawValue).whereField("ownerID", isEqualTo: uid)
            .whereField("createdAt", isGreaterThanOrEqualTo: FirebaseFirestore.Timestamp(date: from))
            .whereField("createdAt", isLessThan: FirebaseFirestore.Timestamp(date: to))
            .order(by: "createdAt")
        return listen(q, .activities) { Entry(id: $0.id, document: $0, opened: $1) }
    }

    /// Day notes are listened whole, by `ownerID` alone, as today.
    public nonisolated func dayNotes() -> AsyncStream<ReadState<DayNote>> {
        let q = db.collection(StoreCollection.dayNotes.rawValue).whereField("ownerID", isEqualTo: uid)
        return listen(q, .dayNotes) { DayNote(id: $0.id, document: $0, opened: $1) }
    }

    nonisolated func listen<T: Sendable>(
        _ query: Query, _ c: StoreCollection, _ make: @escaping @Sendable (StoredDocument, JSONObject?) -> T
    ) -> AsyncStream<ReadState<T>> {
        let uid = uid
        let sealer = sealer
        nonisolated(unsafe) let auth = auth
        return AsyncStream { continuation in
            let registration = query.addSnapshotListener(includeMetadataChanges: true) { snapshot, error in
                guard auth.currentUser?.uid == uid else {
                    continuation.finish()
                    return
                }
                guard let snapshot else {
                    continuation.yield(.failed(code: (error as NSError?)?.code ?? -1))
                    continuation.finish()
                    return
                }
                let rows = snapshot.documents.map { doc -> Row<T> in
                    let stored = FirestoreCoding.document(doc)
                    let opened = DocumentContent.open(stored, collection: c.rawValue, sealer: sealer)
                    return Row(id: doc.documentID, value: make(stored, opened), pending: doc.metadata.hasPendingWrites)
                }
                continuation.yield(.rows(rows, fromCache: snapshot.metadata.isFromCache))
            }
            let box = Registration(registration)
            continuation.onTermination = { _ in box.registration.remove() }
        }
    }

    /// The writes issued and not yet seen settled.
    public nonisolated func ledger() -> [LedgerLine] { outbox.lines() }

    // MARK: Writes

    /// Queues `write` and returns once it is durable here: the ledger line on disk and the write in Firestore's
    /// queue. It never waits for the server, so it returns at once offline. A refusal arrives on `sync()`.
    @discardableResult
    public func apply(_ write: DocumentWrite, action: String) throws -> Receipt {
        guard CollectionTable.violations(write).isEmpty, owned(write) else { throw WriteRefusal.badShape }
        let line = try outbox.append(write, action: action)
        let doc = db.collection(write.collection.rawValue).document(write.id)
        let done: @Sendable (Error?) -> Void = { [weak self] error in
            let code = (error as NSError?)?.code
            Task { await self?.settled(line, errorCode: code) }
        }
        waiting.insert(line.sequence)
        switch write.op {
        case .create: doc.setData(FirestoreCoding.data(write), completion: done)
        case .update: doc.updateData(FirestoreCoding.data(write), completion: done)
        case .delete: doc.delete(completion: done)
        }
        publish()
        return Receipt(line: line)
    }

    nonisolated func owned(_ w: DocumentWrite) -> Bool {
        switch w.collection {
        case .keys: w.id == uid
        default: w.op != .create || w["ownerID"] == .value(.string(uid))
        }
    }

    func settled(_ line: LedgerLine, errorCode: Int?) {
        waiting.remove(line.sequence)
        switch errorCode {
        case nil: outbox.remove(line.sequence)
        case FirestoreErrorCode.notFound.rawValue:
            outbox.remove(line.sequence)
            refuse(Refusal(line: line, code: .missing))
        case FirestoreErrorCode.permissionDenied.rawValue, FirestoreErrorCode.invalidArgument.rawValue:
            outbox.remove(line.sequence)
            refuse(Refusal(line: line, code: .refusedByServer))
        default:
            // Not a definite answer: the line stays for the next reconcile.
            break
        }
        publish()
    }

    /// At launch: lines left by an earlier run whose write settled while the app was not running. Waits for the
    /// queue, then checks each created document on the server with the id-bounded owner query (a `get` of a missing
    /// document is denied). A sealed update or a delete cannot be told apart from here, as in the Flutter app, so
    /// their lines are dropped.
    public func reconcile() async {
        let lines = outbox.lines().filter { !waiting.contains($0.sequence) }
        guard !lines.isEmpty else { return }
        do { try await db.waitForPendingWrites() } catch { return }
        for (i, line) in lines.enumerated() {
            // A create undone by a later delete (log, then Undo) is rightly absent.
            let undone = lines[(i + 1)...].contains { $0.op == .delete && $0.path == line.path }
            guard line.op == .create, line.collection != .keys, !undone else {
                outbox.remove(line.sequence)
                continue
            }
            let query = db.collection(line.collection.rawValue).whereField("ownerID", isEqualTo: uid)
                .order(by: FieldPath.documentID()).start(at: [line.id]).end(at: [line.id])
            // No answer from the server: the line stays for the next reconcile.
            guard let found = try? await query.getDocuments(source: .server) else { continue }
            if found.documents.isEmpty { refuse(Refusal(line: line, code: .notLanded)) }
            outbox.remove(line.sequence)
        }
        publish()
    }

    func refuse(_ r: Refusal) { refused.append(r) }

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
}
