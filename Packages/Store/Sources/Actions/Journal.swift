import Foundation
import Store

/// The store as actions see it: point reads for the checks, and the one write call. The Firestore store's
/// conformance must live in the Store package, since `FirestoreStore.apply` is `package`; tests use an in-memory one.
public protocol Journal: Sendable {
    /// Every habit, archived included, oldest first.
    func habits() async throws -> [Habit]
    func entry(id: String) async throws -> Entry?
    /// Whether any entry names `habitID`.
    func hasEntries(habitID: String) async throws -> Bool
    func dayNote(id: String) async throws -> DayNote?
    /// One document of a born-sealed collection (`StoreCollection.bornSealed`).
    func record(_ collection: StoreCollection, id: String) async throws -> SealedRecord?
    /// Queues `write` and returns once it is durable on this device (the outbox's ledger line written).
    func apply(_ write: DocumentWrite, action: String) async throws
}

extension Journal {
    func habit(id: String) async throws -> Habit? { try await habits().first { $0.id == id } }
}

/// What a record looks like, for telling whether it moved since an action touched it. Server-stamped fields
/// (`createdAt` on habits and day notes, `updatedAt` everywhere) are left out: they settle after the write.
enum Fingerprint {
    static func of(_ h: Habit) -> String {
        "\(h.archived)|\(h.locked)|" + String(decoding: JSON.encode(h.content), as: UTF8.self)
    }

    static func of(_ e: Entry) -> String {
        "\(e.viceID)|\(e.quantity)|\(e.amount.map { "\($0)" } ?? "-")|\(e.createdAt.seconds).\(e.createdAt.nanoseconds)|"
            + "\(e.locked)|" + String(decoding: JSON.encode(e.content.content), as: UTF8.self)
    }

    static func of(_ n: DayNote) -> String {
        "\(n.locked)|" + String(decoding: JSON.encode(n.content), as: UTF8.self)
    }

    static func of(_ r: SealedRecord) -> String {
        "\(r.locked)|" + String(decoding: JSON.encode(r.opened ?? JSONObject()), as: UTF8.self)
    }

    static func current(_ ref: RecordRef, in journal: Journal) async throws -> String? {
        switch ref.collection {
        case .vices: try await journal.habit(id: ref.id).map(of)
        case .activities: try await journal.entry(id: ref.id).map(of)
        case .dayNotes: try await journal.dayNote(id: ref.id).map(of)
        case .keys: nil
        case .urges, .checkIns, .moods, .weighIns, .trainingSessions, .dayStates:
            try await journal.record(ref.collection, id: ref.id).map(of)
        }
    }
}
