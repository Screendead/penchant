import Actions
import Foundation
import Store
import StoreFirebase

/// The Firestore store as actions see it: `ActionRunner(journal: FirestoreJournal(store), sealer:)`. Reads are the
/// store's cache-first point reads; a write goes through its outbox and returns once the ledger line is on disk.
public struct FirestoreJournal: Journal {
    public let store: FirestoreStore
    /// Opens the household's key for the food shelves; without it they are unavailable.
    let journalKey: JournalKey?

    public init(_ store: FirestoreStore, journalKey: JournalKey? = nil) {
        self.store = store
        self.journalKey = journalKey
    }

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

    public func apply(_ writes: [DocumentWrite], action: String) async throws {
        try await store.apply(writes, action: action)
    }

    public func coachState() async throws -> CoachStateCopy? {
        try await store.coachState().map { CoachStateCopy(plaintext: $0.plaintext, rev: $0.rev) }
    }

    /// Returns once the write is on the server or, offline, once its intent is durable here; a waiting intent
    /// that later meets another device's write becomes a refusal on `sync()`.
    public func applyCoachState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        switch try await store.applyCoachState(write, basedOn: rev, action: action) {
        case .landed, .waiting: return
        case .stale: throw CoachStateWriteError.stale
        case .refused: throw WriteRefusal.badShape
        }
    }

    public func appState() async throws -> AppStateCopy? {
        try await store.appState().map { AppStateCopy(plaintext: $0.plaintext, rev: $0.rev) }
    }

    public func applyAppState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        guard write.collection == .appState else { throw WriteRefusal.badShape }
        switch try await store.applyRevState(write, basedOn: rev, action: action) {
        case .landed, .waiting: return
        case .stale: throw CoachStateWriteError.stale
        case .refused: throw WriteRefusal.badShape
        }
    }

    /// The home this account is in now, resolved afresh for each action.
    public func foodShelves() async throws -> any FoodShelves {
        guard let journalKey else { throw ShelfError.unavailable }
        return try await store.foodShelves(journalKey: journalKey)
    }
}
