import Actions
import Foundation
import Store
import StoreFirebase

/// The Firestore store as actions see it: `ActionRunner(journal: FirestoreJournal(store), sealer:)`. Reads are the
/// store's cache-first point reads; a write goes through its outbox and returns once the ledger line is on disk.
public struct FirestoreJournal: Journal {
    public let store: FirestoreStore

    public init(_ store: FirestoreStore) { self.store = store }

    public func habits() async throws -> [Habit] { try await store.currentHabits() }

    public func entry(id: String) async throws -> Entry? { try await store.currentEntry(id: id) }

    public func hasEntries(habitID: String) async throws -> Bool { try await store.anyEntry(habitID: habitID) }

    public func dayNote(id: String) async throws -> DayNote? { try await store.currentDayNote(id: id) }

    public func record(_ collection: StoreCollection, id: String) async throws -> SealedRecord? {
        try await store.currentRecord(collection, id: id)
    }

    public func apply(_ write: DocumentWrite, action: String) async throws {
        try await store.apply(write, action: action)
    }
}
