import Foundation

/// Why a write was refused on the device, before it reached Firestore.
public enum WriteRefusal: Error, Equatable, Sendable {
    /// The envelope would be over the largest field bucket.
    case tooLarge
    /// A locked document has no content to write back.
    case locked
    /// `quantity` must be a whole number above 0.
    case badQuantity
    /// Fields the collection table refuses, or a create for another owner.
    case badShape
}

extension Habit {
    /// A new habit, to be created with `Writes.createHabit`.
    public init(id: String, ownerID: String, name: String, unit: HabitUnit, category: HabitCategory) {
        self.init(id: id, document: StoredDocument(id: id, data: []), opened: JSONObject())
        self.ownerID = ownerID
        self.name = name
        self.unit = unit
        self.category = category
        categoryStored = true
    }

    /// The sealed fields in the Flutter app's order (`addVice`, `updateVice`), then the keys this build does not
    /// know.
    public var content: JSONObject {
        var o = JSONObject(["name": .string(name), "unit": .string(unit.rawValue), "category": .string(category.rawValue)])
        if let unitLabel { o["unitLabel"] = .string(unitLabel) }
        if let unitSingular { o["unitSingular"] = .string(unitSingular) }
        if let costPerUnit { o["costPerUnit"] = .double(costPerUnit) }
        if let currency { o["currency"] = .string(currency) }
        if let line { for (k, v) in line.content { o[k] = v } }
        if let strength { for (k, v) in strength.content { o[k] = v } }
        if let aliases { o["aliases"] = .array(aliases.map(JSONValue.string)) }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

extension DayNote {
    /// A day note's sealed fields as `dayNoteContent` writes them.
    public static func content(text: String, triggers: [String] = [], followUp: FollowUp? = nil) -> JSONObject {
        var o = JSONObject(["text": .string(text), "triggers": .array(triggers.map(JSONValue.string))])
        if let followUp { for (k, v) in followUp.content { o[k] = v } }
        return o
    }

    /// `{uid}_{day}`: one note per person per day, as the rules require.
    public static func id(ownerID: String, day: DayKey) -> String { "\(ownerID)_\(day.text)" }
}

/// The server's key record, `keys/{uid}`: plaintext, never secret.
public struct KeyRecord: Equatable, Sendable {
    public var keyID: String
    public var wrapped: Data
    public var createdAt: Timestamp
    public var saved: Bool
    public var cardDismissed: Bool

    public init(keyID: String, wrapped: Data, createdAt: Timestamp, saved: Bool = false, cardDismissed: Bool = false) {
        self.keyID = keyID
        self.wrapped = wrapped
        self.createdAt = createdAt
        self.saved = saved
        self.cardDismissed = cardDismissed
    }

    /// The record for a journal key wrapped under its recovery key.
    public init(journalKey: JournalKey, recoveryKey: RecoveryKey, uid: String, now: Date) {
        self.init(
            keyID: journalKey.keyID, wrapped: journalKey.wrap(recoveryKey: recoveryKey, uid: uid),
            createdAt: Timestamp(date: now))
    }

    /// Nil for a record the Flutter app would also call unreadable.
    public init?(_ document: StoredDocument) {
        guard let keyID = document["keyID"]?.string, let wrapped = document["wrapped"]?.bytes,
            case .timestamp(let s, let n)? = document["createdAt"]
        else { return nil }
        self.init(
            keyID: keyID, wrapped: wrapped, createdAt: Timestamp(seconds: s, nanoseconds: n),
            saved: document["saved"] == .bool(true), cardDismissed: document["cardDismissed"] == .bool(true))
    }
}

extension Timestamp {
    public init(date: Date) {
        // A stored millisecond read as a `Date` can fall a hair short of itself.
        let ms = (date.timeIntervalSince1970 * 1000 + 0.001).rounded(.down)
        let seconds = Int64((ms / 1000).rounded(.down))
        self.init(seconds: seconds, nanoseconds: (Int64(ms) - seconds * 1000) * 1_000_000)
    }

    public var date: Date { Date(timeIntervalSince1970: Double(seconds) + Double(nanoseconds) / 1e9) }
}

/// Every document write the store makes, in the stored shape the rules accept. Content is sealed here, with the
/// context the collection table names; nothing else seals a document. `package`: outside this package only Actions'
/// public API can lead to a write.
package enum Writes {
    static func sealed(_ content: JSONObject, _ c: StoreCollection, _ id: String, _ sealer: Sealer) throws(WriteRefusal)
        -> WriteValue
    {
        do {
            return .value(.bytes(try sealer.sealFields(content, context: SealContext.document(c.rawValue, id))))
        } catch {
            throw .tooLarge
        }
    }

    static func stamp(_ c: StoreCollection) -> [(name: String, value: WriteValue)] {
        CollectionTable.rule(c).stamped ? [("updatedAt", .serverTime)] : []
    }

    // MARK: Habits

    package static func createHabit(_ habit: Habit, sealer: Sealer) throws(WriteRefusal) -> DocumentWrite {
        DocumentWrite(
            collection: .vices, id: habit.id, op: .create,
            fields: [
                ("sealed", try sealed(habit.content, .vices, habit.id, sealer)),
                ("ownerID", .value(.string(habit.ownerID))),
                ("createdAt", .serverTime),
                ("archived", .value(.bool(false))),
            ])
    }

    /// The whole content again, sealed; a legacy habit's plaintext content goes in the same write.
    package static func updateHabit(_ habit: Habit, sealer: Sealer) throws(WriteRefusal) -> DocumentWrite {
        guard !habit.locked else { throw .locked }
        return DocumentWrite(
            collection: .vices, id: habit.id, op: .update,
            fields: [("sealed", try sealed(habit.content, .vices, habit.id, sealer))]
                + CollectionTable.rule(.vices).legacyContent.map { ($0, .delete) })
    }

    package static func archiveHabit(id: String, archived: Bool) -> DocumentWrite {
        DocumentWrite(collection: .vices, id: id, op: .update, fields: [("archived", .value(.bool(archived)))])
    }

    // MARK: Entries

    /// A new entry. The habit must already be on the server: the rules read it, and a batch's other writes are
    /// invisible to that read, so a habit and its first entry never share a batch.
    package static func createEntry(
        id: String, ownerID: String, viceID: String, measure: StoredMeasure, createdAt: Date, content: EntryContent,
        sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        try createEntry(
            id: id, ownerID: ownerID, viceID: viceID, measure: measure, at: Timestamp(date: createdAt), content: content, sealer: sealer)
    }

    package static func createEntry(
        id: String, ownerID: String, viceID: String, measure: StoredMeasure, at: Timestamp, content: EntryContent, sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        guard measure.quantity > 0 else { throw .badQuantity }
        var fields: [(name: String, value: WriteValue)] = []
        if let amount = measure.amount { fields.append(("amount", .value(.double(amount)))) }
        fields += [
            ("createdAt", .value(.timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds))),
            ("ownerID", .value(.string(ownerID))),
            ("quantity", .value(.int(Int64(measure.quantity)))),
            ("viceID", .value(.string(viceID))),
            ("sealed", try sealed(content.content, .activities, id, sealer)),
        ]
        return DocumentWrite(collection: .activities, id: id, op: .create, fields: fields + stamp(.activities))
    }

    /// Only what changes is written: an untouched plaintext field may hold a legacy value. New content is the
    /// whole envelope; a legacy entry's plaintext triggers go in the same write.
    package static func updateEntry(
        id: String, measure: StoredMeasure? = nil, createdAt: Date? = nil, content: EntryContent? = nil,
        sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        var fields: [(name: String, value: WriteValue)] = []
        if let measure {
            guard measure.quantity > 0 else { throw .badQuantity }
            fields.append(("quantity", .value(.int(Int64(measure.quantity)))))
            // As the Flutter app: an amount is written when there is one and never removed; a whole number that
            // replaces one comes as `stored(keepAmount: true)`.
            if let amount = measure.amount { fields.append(("amount", .value(.double(amount)))) }
        }
        if let createdAt {
            let at = Timestamp(date: createdAt)
            fields.append(("createdAt", .value(.timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds))))
        }
        if let content {
            fields.append(("sealed", try sealed(content.content, .activities, id, sealer)))
            fields += CollectionTable.rule(.activities).legacyContent.map { ($0, .delete) }
        }
        return DocumentWrite(collection: .activities, id: id, op: .update, fields: fields + stamp(.activities))
    }

    // MARK: Day notes

    /// The note for `day`. A create where another device already made that day's note is refused by the server;
    /// a replacement changes the envelope alone, since the rules fix `ownerID`, `day` and `createdAt`.
    package static func setDayNote(
        ownerID: String, day: DayKey, content: JSONObject, replacing: Bool, sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        let id = DayNote.id(ownerID: ownerID, day: day)
        let envelope = try sealed(content, .dayNotes, id, sealer)
        let fields: [(name: String, value: WriteValue)] =
            replacing
            ? [("sealed", envelope)]
            : [
                ("sealed", envelope), ("ownerID", .value(.string(ownerID))), ("day", .value(.string(day.text))),
                ("createdAt", .serverTime),
            ]
        return DocumentWrite(
            collection: .dayNotes, id: id, op: replacing ? .update : .create, fields: fields + stamp(.dayNotes))
    }

    // MARK: Born-sealed records

    /// A new urge, check-in, mood, weigh-in or session: the envelope, the owner, the device's time and `plain`
    /// (an urge's `viceID`).
    package static func createRecord(
        _ c: StoreCollection, id: String, ownerID: String, createdAt: Date, content: JSONObject,
        plain: [(name: String, value: WriteValue)] = [], sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        try createRecord(c, id: id, ownerID: ownerID, at: Timestamp(date: createdAt), content: content, plain: plain, sealer: sealer)
    }

    /// The rules never let `createdAt` change, so two devices writing one document must give it the same to the nanosecond.
    package static func createRecord(
        _ c: StoreCollection, id: String, ownerID: String, at: Timestamp, content: JSONObject,
        plain: [(name: String, value: WriteValue)] = [], sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        return DocumentWrite(
            collection: c, id: id, op: .create,
            fields: [("sealed", try sealedRecord(content, c, id, sealer)), ("ownerID", .value(.string(ownerID)))] + plain
                + [("createdAt", .value(.timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds)))] + stamp(c))
    }

    /// The envelope alone: the rules fix every other field.
    package static func updateRecord(_ c: StoreCollection, id: String, content: JSONObject, sealer: Sealer)
        throws(WriteRefusal) -> DocumentWrite
    {
        DocumentWrite(collection: c, id: id, op: .update, fields: [("sealed", try sealedRecord(content, c, id, sealer))] + stamp(c))
    }

    /// A record as it was, made again under its id with its first `createdAt` and plaintext fields.
    package static func recreateRecord(_ r: SealedRecord, sealer: Sealer) throws(WriteRefusal) -> DocumentWrite {
        guard let content = r.opened else { throw .locked }
        let plain: [(name: String, value: WriteValue)] = ["viceID", "day"].compactMap { name in
            r.document[name].map { (name, .value($0)) }
        }
        return try createRecord(
            r.collection, id: r.id, ownerID: r.ownerID, at: r.createdAt, content: content, plain: plain,
            sealer: sealer)
    }

    static func sealedRecord(_ content: JSONObject, _ c: StoreCollection, _ id: String, _ sealer: Sealer)
        throws(WriteRefusal) -> WriteValue
    {
        guard let cap = c.fileCap else { return try sealed(content, c, id, sealer) }
        return try sealedFile(JSON.encode(content), c, id, cap: cap, sealer)
    }

    static func sealedFile(_ plaintext: Data, _ c: StoreCollection, _ id: String, cap: Int, _ sealer: Sealer)
        throws(WriteRefusal) -> WriteValue
    {
        let envelope = sealer.sealFile(plaintext, context: SealContext.document(c.rawValue, id))
        guard envelope.count <= cap + 29 else { throw .tooLarge }
        return .value(.bytes(envelope))
    }

    // MARK: The coach's photos

    /// A picture sent to the coach: the JPEG itself in the envelope, at the device's time.
    package static func createPhoto(id: String, ownerID: String, jpeg: Data, createdAt: Date, sealer: Sealer) throws(WriteRefusal) -> DocumentWrite {
        guard CoachPhotoFile.isJPEG(jpeg) else { throw .badShape }
        guard jpeg.count <= CoachPhotoFile.maxBytes else { throw .tooLarge }
        let at = Timestamp(date: createdAt)
        return DocumentWrite(
            collection: .coachPhotos, id: id, op: .create,
            fields: [
                ("sealed", try sealedFile(jpeg, .coachPhotos, id, cap: StoreCollection.coachPhotos.fileCap!, sealer)),
                ("ownerID", .value(.string(ownerID))),
                ("createdAt", .value(.timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds))),
            ])
    }

    // MARK: The coach state and the app state

    /// `coachState/{uid}` written whole from `plaintext` (`CoachState.encode` or `.rewrite`). `rev` is the stored
    /// one plus 1, or 1 for the first write; the rules refuse any other, so this goes only through
    /// `Journal.applyCoachState`.
    package static func coachState(uid: String, plaintext: Data, rev: Int64, createdAt: Date, sealer: Sealer)
        throws(WriteRefusal) -> DocumentWrite
    {
        try revState(.coachState, uid: uid, plaintext: plaintext, rev: rev, createdAt: createdAt, sealer: sealer)
    }

    /// `appState/{uid}`, as `coachState` is written; goes only through `Journal.applyAppState`.
    package static func appState(uid: String, plaintext: Data, rev: Int64, createdAt: Date, sealer: Sealer)
        throws(WriteRefusal) -> DocumentWrite
    {
        try revState(.appState, uid: uid, plaintext: plaintext, rev: rev, createdAt: createdAt, sealer: sealer)
    }

    static func revState(
        _ c: StoreCollection, uid: String, plaintext: Data, rev: Int64, createdAt: Date, sealer: Sealer
    ) throws(WriteRefusal) -> DocumentWrite {
        let envelope = try sealedFile(plaintext, c, uid, cap: c.fileCap!, sealer)
        guard rev > 1 else {
            let at = Timestamp(date: createdAt)
            return DocumentWrite(
                collection: c, id: uid, op: .create,
                fields: [
                    ("sealed", envelope), ("ownerID", .value(.string(uid))),
                    ("createdAt", .value(.timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds))),
                    ("rev", .value(.int(1))),
                ])
        }
        return DocumentWrite(collection: c, id: uid, op: .update, fields: [("sealed", envelope), ("rev", .value(.int(rev)))])
    }

    // MARK: A plan's shopping ticks

    /// The rules' bound on a `ticks` envelope's plaintext bucket.
    package static let ticksCap = 65536

    /// A person's own plan's `ticks` alone, a second file envelope bound to the plan's path plus `/ticks`
    /// (`writeTicks` in meal_plan_store.dart): `sealed` is left as it is.
    package static func planTicks(id: String, ticks: JSONObject, sealer: Sealer) throws(WriteRefusal) -> DocumentWrite {
        let context = SealContext.ticks(ofPath: SealContext.document(StoreCollection.mealPlans.rawValue, id))
        let envelope = sealer.sealFile(JSON.encode(ticks), context: context)
        guard envelope.count <= ticksCap + 29 else { throw .tooLarge }
        return DocumentWrite(collection: .mealPlans, id: id, op: .update, fields: [("ticks", .value(.bytes(envelope)))])
    }

    // MARK: Deletes and the key record

    package static func delete(_ c: StoreCollection, id: String) -> DocumentWrite {
        DocumentWrite(collection: c, id: id, op: .delete, fields: [])
    }

    /// `keys/{uid}`, written whole: created in a transaction, replaced by a new recovery key.
    package static func keyRecord(uid: String, _ r: KeyRecord, op: WriteOp = .create) -> DocumentWrite {
        DocumentWrite(
            collection: .keys, id: uid, op: op,
            fields: [
                ("keyID", .value(.string(r.keyID))),
                ("wrapped", .value(.bytes(r.wrapped))),
                ("createdAt", .value(.timestamp(seconds: r.createdAt.seconds, nanoseconds: r.createdAt.nanoseconds))),
                ("saved", .value(.bool(r.saved))),
                ("cardDismissed", .value(.bool(r.cardDismissed))),
            ])
    }
}
