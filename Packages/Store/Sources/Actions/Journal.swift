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
    /// Queues `writes` so that they land together or not at all. A document written twice (an answer replaced: delete,
    /// then create) lands one write at a time, but all are durable here or none is.
    func apply(_ writes: [DocumentWrite], action: String) async throws
    /// Requirements, not only extension methods, so an action holding `any Journal` reaches the conformer's own.
    func coachState() async throws -> CoachStateCopy?
    func applyCoachState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws
    func appState() async throws -> AppStateCopy?
    func applyAppState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws
    /// The kitchen, plans, children and what hangs off them, in the household when the person is in one.
    func foodShelves() async throws -> any FoodShelves
}

extension Journal {
    /// One after another, for a journal in memory, where a write cannot fail half way.
    public func apply(_ writes: [DocumentWrite], action: String) async throws {
        for w in writes { try await apply(w, action: action) }
    }
}

/// The coach state as stored: the envelope's plaintext, kept whole so a rewrite keeps keys this build does not
/// know, and the `rev` it was read at.
public struct CoachStateCopy: Equatable, Sendable {
    public let plaintext: Data
    public let rev: Int64
    public init(plaintext: Data, rev: Int64) {
        self.plaintext = plaintext
        self.rev = rev
    }
    public var state: CoachState { CoachState.decode(plaintext) }
}

/// The app state as stored, kept whole as the coach state is, and the `rev` it was read at.
public struct AppStateCopy: Equatable, Sendable {
    public let plaintext: Data
    public let rev: Int64
    public init(plaintext: Data, rev: Int64) {
        self.plaintext = plaintext
        self.rev = rev
    }
    public var state: AppState { AppState.decode(plaintext) }
}

/// Also thrown for the app state.
public enum CoachStateWriteError: Error, Equatable, Sendable {
    /// Another device wrote first: read again and re-apply.
    case stale
    /// This journal cannot write the coach state yet.
    case unavailable
}

extension Journal {
    /// The person's `coachState` document; nil when none exists. Saved foods, the intake answers, the coach's
    /// weeks, the ledger and medals all live inside it.
    public func coachState() async throws -> CoachStateCopy? { nil }

    /// Writes `write` (from `Writes.coachState`) only while the stored `rev` is still `basedOn` (nil: no document
    /// yet), and returns once that is durable on this device. Throws `CoachStateWriteError.stale` otherwise.
    public func applyCoachState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        throw CoachStateWriteError.unavailable
    }

    /// The person's `appState` document; nil when none exists.
    public func appState() async throws -> AppStateCopy? { nil }

    /// As `applyCoachState`, for a write from `Writes.appState`.
    public func applyAppState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        throw CoachStateWriteError.unavailable
    }

    public func foodShelves() async throws -> any FoodShelves { throw ShelfError.unavailable }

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
        // The areas alone, read where writes land first: an intake answer in between leaves Undo of a choice open.
        case .appState: try await journal.appState()?.state.areas.map { $0.sorted().joined(separator: ",") } ?? "-"
        case .vices: try await journal.habit(id: ref.id).map(of)
        case .activities: try await journal.entry(id: ref.id).map(of)
        case .dayNotes: try await journal.dayNote(id: ref.id).map(of)
        case .keys, .coachPhotos: nil
        // Checked only for `restoreFoods`, so it covers what that step puts back (UndoAction.check).
        case .coachState: try await journal.coachState().map { FoodRules.fingerprint($0.state) } ?? "-"
        case .urges, .checkIns, .moods, .weighIns, .trainingSessions, .dayStates, .meals, .trainingProfiles,
            .coachThread, .screenDays, .kitchenItems, .mealPlans, .dependents, .foodSpend, .shoppingLists, .mealExtras,
            .dateMarkers, .calls:
            try await journal.record(ref.collection, id: ref.id).map(of)
        }
    }
}
