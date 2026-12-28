@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Synchronization

/// One-shot reads for actions' checks (`FirestoreJournal`), never for screens: a screen renders the watched stream.
/// Each reads the cache first, so a write still in Firestore's queue reads back at once, online or not. A cache
/// miss is not absence (entries are cached by window), so a miss asks again with `onMiss`, and `.default` waits
/// `patience` for it: a finished session or an answer is saved here whatever the signal. A document wrongly taken for
/// absent is created again, which the rules refuse and the person is told.
extension FirestoreStore {
    /// Every habit, archived included, oldest first. Bounded by owner alone, so a habit with no `createdAt` still
    /// counts for a name check.
    package nonisolated func currentHabits() async throws -> [Habit] {
        let q = db.collection(StoreCollection.vices.rawValue).whereField("ownerID", isEqualTo: uid)
        let habits = try await read(q, .vices, onMiss: .default) { Habit(id: $0.id, document: $0, opened: $1) }
        return habits.sorted {
            ($0.createdAt.seconds, $0.createdAt.nanoseconds, $0.id)
                < ($1.createdAt.seconds, $1.createdAt.nanoseconds, $1.id)
        }
    }

    package nonisolated func currentEntry(id: String) async throws -> Entry? {
        try await read(one(.activities, id), .activities, onMiss: .default) {
            Entry(id: $0.id, document: $0, opened: $1)
        }.first
    }

    package nonisolated func currentDayNote(id: String) async throws -> DayNote? {
        try await read(one(.dayNotes, id), .dayNotes, onMiss: .default) {
            DayNote(id: $0.id, document: $0, opened: $1)
        }.first
    }

    package nonisolated func currentRecord(_ c: StoreCollection, id: String) async throws -> SealedRecord? {
        let sealer = sealer
        return try await read(one(c, id), c, onMiss: .default) { d, _ in SealedRecord(c, document: d, sealer: sealer) }.first
    }

    /// One of the coach's photos. A miss here is asked of the server, and throws when it cannot answer: "deleted" is only
    /// said of one the server does not have.
    public nonisolated func coachPhoto(_ id: String) async throws -> PhotoRead {
        let sealer = sealer
        return try await read(one(.coachPhotos, id), .coachPhotos, onMiss: .server) { d, _ in PhotoRead.open(d, sealer: sealer) }.first ?? .gone
    }

    /// A miss goes to the server and throws when it cannot answer: a wrong "none" lets Undo delete a habit whose
    /// entries this device never cached.
    package nonisolated func anyEntry(habitID: String) async throws -> Bool {
        let q = db.collection(StoreCollection.activities.rawValue).whereField("ownerID", isEqualTo: uid)
            .whereField("viceID", isEqualTo: habitID).limit(to: 1)
        return try await !read(q, .activities, onMiss: .server) { d, _ in d.id }.isEmpty
    }

    /// The entries and meals made since, as the server has them with what this phone is still sending; nil when it does not
    /// answer. This phone's copy may be behind a change another device made.
    public nonisolated func confirmed(entriesFrom: Date, mealsFrom: Date) async -> (entries: [Entry], meals: [SealedRecord])? {
        let meals = db.query(.since(.meals), uid)
            .whereField("createdAt", isGreaterThanOrEqualTo: FirebaseFirestore.Timestamp(date: mealsFrom)).ordered(.since(.meals))
        guard !streams.isClosed, auth.currentUser?.uid == uid,
            let entries = try? await entriesQuery(from: entriesFrom, to: .distantFuture).getDocuments(source: .server).documents,
            let logged = try? await meals.getDocuments(source: .server).documents, auth.currentUser?.uid == uid
        else { return nil }
        return (
            entries.map { doc in
                let stored = FirestoreCoding.document(doc)
                return Entry(id: doc.documentID, document: stored, opened: DocumentContent.open(stored, collection: StoreCollection.activities.rawValue, sealer: sealer))
            },
            logged.map { SealedRecord(.meals, document: FirestoreCoding.document($0), sealer: sealer) }
        )
    }

    public nonisolated func isGone(entry id: String) async -> Bool {
        guard !streams.isClosed, auth.currentUser?.uid == uid else { return false }
        return (try? await one(.activities, id).getDocuments(source: .server).documents.isEmpty) ?? false
    }

    /// The owner query bounded to one id: a `get` of a missing document is denied.
    nonisolated func one(_ c: StoreCollection, _ id: String) -> Query {
        db.collection(c.rawValue).whereField("ownerID", isEqualTo: uid)
            .order(by: FieldPath.documentID()).start(at: [id]).end(at: [id])
    }

    nonisolated func read<T: Sendable>(
        _ query: Query, _ c: StoreCollection, onMiss: FirestoreSource,
        _ make: @Sendable (StoredDocument, JSONObject?) -> T
    ) async throws -> [T] {
        guard !streams.isClosed, auth.currentUser?.uid == uid else { throw StoreClosed() }
        var docs = (try? await query.getDocuments(source: .cache).documents) ?? []
        if docs.isEmpty { docs = onMiss == .server ? try await query.getDocuments(source: .server).documents : try await Self.inTime(query) }
        guard auth.currentUser?.uid == uid else { throw StoreClosed() }
        let one = docs.count == 1
        return docs.map { doc in
            let stored = FirestoreCoding.document(doc)
            if one { shown.note(stored, c) }
            return make(stored, DocumentContent.open(stored, collection: c.rawValue, sealer: sealer))
        }
    }

    static let patience: Duration = .seconds(2)

    /// What the server or the cache answers within `patience`, else nothing. Firestore cannot be told to stop asking.
    nonisolated static func inTime(_ query: Query) async throws -> [QueryDocumentSnapshot] {
        nonisolated(unsafe) let query = query
        return try await first(
            { try await query.getDocuments(source: .default).documents }, orAfterPatience: { [] })
    }

    /// The server's copy when it answers within `patience`, else this phone's; with none here, however long the server
    /// takes.
    nonisolated static func latest(_ ref: DocumentReference) async throws -> DocumentSnapshot {
        nonisolated(unsafe) let ref = ref
        return try await first(
            {
                try EndedFirestores.check(ref.firestore)
                return try await ref.getDocument(source: .default)
            },
            orAfterPatience: {
                guard (try? EndedFirestores.check(ref.firestore)) != nil else { return nil }
                return try? await ref.getDocument(source: .cache)
            })
    }

    /// The same of a query, for which an empty copy here says nothing.
    nonisolated static func latest(_ query: Query) async throws -> [QueryDocumentSnapshot] {
        nonisolated(unsafe) let query = query
        return try await first(
            {
                try EndedFirestores.check(query.firestore)
                return try await query.getDocuments(source: .default).documents
            },
            orAfterPatience: {
                guard (try? EndedFirestores.check(query.firestore)) != nil else { return nil }
                guard let here = try? await query.getDocuments(source: .cache).documents, !here.isEmpty else { return nil }
                return here
            })
    }

    /// `ask`'s answer, or `instead`'s when that comes first and is not nil.
    private nonisolated static func first<T>(
        _ ask: @escaping @Sendable () async throws -> T, orAfterPatience instead: @escaping @Sendable () async -> T?
    ) async throws -> T {
        let answer: Result<Unchecked<T>, any Error> = await withCheckedContinuation { c in
            let once = Mutex(Optional(c))
            let say = { @Sendable (r: Result<Unchecked<T>, any Error>) in once.withLock { $0.take() }?.resume(returning: r) }
            Task {
                do { say(.success(Unchecked(value: try await ask()))) } catch { say(.failure(error)) }
            }
            Task {
                try? await Task.sleep(for: patience)
                guard once.withLock({ $0 != nil }) else { return }
                if let value = await instead() { say(.success(Unchecked(value: value))) }
            }
        }
        return try answer.get().value
    }

    private struct Unchecked<T>: @unchecked Sendable { let value: T }
}

/// The Firestore instances sign-out and the erase have ended. Any call on one but `clearPersistence` throws an Objective-C
/// exception, which ends the app, and a point read asks again seconds after it began.
enum EndedFirestores {
    private static let ended = Mutex<Set<ObjectIdentifier>>([])

    /// Before `terminate`. A new instance may take an ended one's address, so each is taken off as it is made.
    static func end(_ db: Firestore) { ended.withLock { _ = $0.insert(ObjectIdentifier(db)) } }
    static func began(_ db: Firestore) { ended.withLock { _ = $0.remove(ObjectIdentifier(db)) } }

    static func check(_ db: Firestore) throws {
        if ended.withLock({ $0.contains(ObjectIdentifier(db)) }) { throw StoreClosed() }
    }
}
