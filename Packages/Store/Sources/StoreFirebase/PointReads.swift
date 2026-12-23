@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// One-shot reads for actions' checks (`FirestoreJournal`), never for screens: a screen renders the watched stream.
/// Each reads the cache first, so a write still in Firestore's queue reads back at once, online or not. A cache
/// miss is not absence (entries are cached by window), so a miss asks again with `onMiss`.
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

    /// A miss goes to the server and throws when it cannot answer: a wrong "none" lets Undo delete a habit whose
    /// entries this device never cached.
    package nonisolated func anyEntry(habitID: String) async throws -> Bool {
        let q = db.collection(StoreCollection.activities.rawValue).whereField("ownerID", isEqualTo: uid)
            .whereField("viceID", isEqualTo: habitID).limit(to: 1)
        return try await !read(q, .activities, onMiss: .server) { d, _ in d.id }.isEmpty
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
        if docs.isEmpty { docs = try await query.getDocuments(source: onMiss).documents }
        guard auth.currentUser?.uid == uid else { throw StoreClosed() }
        let one = docs.count == 1
        return docs.map { doc in
            let stored = FirestoreCoding.document(doc)
            if one { shown.note(stored, c) }
            return make(stored, DocumentContent.open(stored, collection: c.rawValue, sealer: sealer))
        }
    }
}
