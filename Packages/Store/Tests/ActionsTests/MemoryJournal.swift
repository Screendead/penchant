import Foundation
import Store
import Testing

@testable import Actions

/// An in-memory store that behaves as Firestore does for these writes: a create on an existing id and an update
/// of a missing document fail, an update merges only its fields, and reads open the envelopes with the real
/// models. Every write must fit the collection table.
actor MemoryJournal: Journal {
    let sealer: Sealer
    var now: Date
    var docs: [StoreCollection: [String: StoredFields]] = [:]
    var written: [(DocumentWrite, String)] = []

    init(sealer: Sealer, now: Date) {
        self.sealer = sealer
        self.now = now
    }

    /// The shelves the food actions reach; a test sets a household's to try one. A person's own by default.
    var shelves = MemoryFoodShelves(home: .own(uid: "u"))

    func use(_ shelves: MemoryFoodShelves) { self.shelves = shelves }

    func foodShelves() async throws -> any FoodShelves { shelves }

    struct Rejected: Error {}

    func apply(_ w: DocumentWrite, action: String) async throws {
        guard CollectionTable.violations(w).isEmpty else { throw Rejected() }
        let existing = docs[w.collection]?[w.id]
        func value(_ v: WriteValue) -> StoredValue? {
            switch v {
            case .value(let s): s
            case .serverTime:
                .timestamp(
                    seconds: Int64(now.timeIntervalSince1970.rounded(.down)), nanoseconds: 0)
            case .delete: nil
            }
        }
        switch w.op {
        case .create:
            guard existing == nil else { throw Rejected() }
            docs[w.collection, default: [:]][w.id] = w.fields.compactMap { f in value(f.value).map { (f.name, $0) } }
        case .update:
            guard var fields = existing else { throw Rejected() }
            for f in w.fields {
                fields.removeAll { $0.key == f.name }
                if let v = value(f.value) { fields.append((f.name, v)) }
            }
            docs[w.collection]![w.id] = fields
        case .delete:
            docs[w.collection]?[w.id] = nil
        }
        written.append((w, action))
    }

    func appState() async throws -> AppStateCopy? {
        guard let (id, fields) = docs[.appState]?.first else { return nil }
        let d = StoredDocument(id: id, data: fields)
        guard let envelope = d["sealed"]?.bytes, case .int(let rev)? = d["rev"],
            let plaintext = try? sealer.openFile(envelope, context: SealContext.document("appState", id))
        else { return nil }
        return AppStateCopy(plaintext: plaintext, rev: rev)
    }

    func applyAppState(_ w: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        guard try await appState()?.rev == rev else { throw CoachStateWriteError.stale }
        try await apply(w, action: action)
    }

    func coachState() async throws -> CoachStateCopy? {
        guard let (id, fields) = docs[.coachState]?.first else { return nil }
        let d = StoredDocument(id: id, data: fields)
        guard let envelope = d["sealed"]?.bytes, case .int(let rev)? = d["rev"],
            let plaintext = try? sealer.openFile(envelope, context: SealContext.document("coachState", id))
        else { return nil }
        return CoachStateCopy(plaintext: plaintext, rev: rev)
    }

    func applyCoachState(_ w: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        guard try await coachState()?.rev == rev else { throw CoachStateWriteError.stale }
        try await apply(w, action: action)
    }

    func stored(_ c: StoreCollection, _ id: String) -> StoredDocument? {
        docs[c]?[id].map { StoredDocument(id: id, data: $0) }
    }

    func opened(_ d: StoredDocument, _ c: StoreCollection) -> JSONObject? {
        DocumentContent.open(d, collection: c.rawValue, sealer: sealer)
    }

    func habits() async throws -> [Habit] {
        (docs[.vices] ?? [:]).map { id, f in
            let d = StoredDocument(id: id, data: f)
            return Habit(id: id, document: d, opened: opened(d, .vices))
        }.sorted {
            ($0.createdAt.seconds, $0.createdAt.nanoseconds, $0.id) < ($1.createdAt.seconds, $1.createdAt.nanoseconds, $1.id)
        }
    }

    func entry(id: String) async throws -> Entry? {
        stored(.activities, id).map { Entry(id: id, document: $0, opened: opened($0, .activities)) }
    }

    func entries() -> [Entry] {
        (docs[.activities] ?? [:]).keys.sorted().compactMap { id in
            stored(.activities, id).map { Entry(id: id, document: $0, opened: opened($0, .activities)) }
        }
    }

    func hasEntries(habitID: String) async throws -> Bool { entries().contains { $0.viceID == habitID } }

    func dayNote(id: String) async throws -> DayNote? {
        stored(.dayNotes, id).map { DayNote(id: id, document: $0, opened: opened($0, .dayNotes)) }
    }

    func record(_ c: StoreCollection, id: String) async throws -> SealedRecord? {
        stored(c, id).map { SealedRecord(c, document: $0, sealer: sealer) }
    }

    func tick(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }

    // MARK: Seeding, through the store's own writes

    func seedHabit(
        id: String, name: String, owner: String, unit: HabitUnit = .item, archived: Bool = false,
        sealer other: Sealer? = nil
    ) async throws {
        let h = Habit(id: id, ownerID: owner, name: name, unit: unit, category: .other)
        try await apply(try Writes.createHabit(h, sealer: other ?? sealer), action: "seed")
        if archived { try await apply(Writes.archiveHabit(id: id, archived: true), action: "seed") }
        tick(1)
    }

    func seedEntry(id: String, habit: String, owner: String, quantity: Double, at: Date, tags: [String] = [], note: String? = nil)
        async throws
    {
        var c = EntryContent(JSONObject(), keepRest: false)
        c.triggers = tags
        c.note = note
        try await apply(
            try Writes.createEntry(
                id: id, ownerID: owner, viceID: habit, measure: EntryRules.measure(quantity).stored(), createdAt: at,
                content: c, sealer: sealer), action: "seed")
    }

    func seedNote(owner: String, day: String, text: String, triggers: [String] = []) async throws {
        try await apply(
            try Writes.setDayNote(
                ownerID: owner, day: DayKey(parsing: day)!, content: DayNote.content(text: text, triggers: triggers),
                replacing: false, sealer: sealer), action: "seed")
    }
}

enum World {
    static let person = "uid-1"
    static let sealer = try! Sealer(key: Data(repeating: 1, count: 32))
    static let otherKey = try! Sealer(key: Data(repeating: 2, count: 32))
    static let now = Schema.date("2026-12-18T12:00:00Z")!
    static let london = TimeZone(identifier: "Europe/London")!
    /// One for every context, so ids never repeat within a test.
    static let counter = Counter()

    static func ctx(
        _ now: Date = now, via: LoggedVia = .sheet, far: @escaping @Sendable (String, Double) -> Bool = { _, _ in false },
        ids counter: Counter = counter
    ) -> ActionContext {
        return ActionContext(
            person: person, locale: Locale(identifier: "en_GB"), timeZone: london, now: now, via: via,
            farAboveUsual: far, newID: { counter.next() })
    }

    /// A journal holding Wine (drinks), an archived Gum, a locked habit, one entry and yesterday's note.
    static func journal() async throws -> (MemoryJournal, ActionRunner) {
        let j = MemoryJournal(sealer: sealer, now: now.addingTimeInterval(-86400 * 30))
        try await j.seedHabit(id: "h-wine", name: "Wine", owner: person, unit: .drink)
        try await j.seedHabit(id: "h-gum", name: "Gum", owner: person, archived: true)
        try await j.seedHabit(id: "h-locked", name: "Secret", owner: person, sealer: otherKey)
        try await j.seedEntry(
            id: "e-1", habit: "h-wine", owner: person, quantity: 2, at: Schema.date("2026-12-18T09:00:00Z")!,
            tags: ["work"], note: "After the meeting")
        try await j.seedNote(owner: person, day: "2026-12-17", text: "A long day.", triggers: ["work"])
        return (j, ActionRunner(journal: j, sealer: sealer))
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> String { lock.withLock { n += 1; return "id-\(n)" } }
}
