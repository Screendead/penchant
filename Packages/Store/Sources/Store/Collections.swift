import Foundation

/// The collections the store writes. Stored names keep "vice" (`vices`, `activities`).
public enum StoreCollection: String, CaseIterable, Sendable {
    case vices, activities, dayNotes, keys
    case urges, checkIns, moods, weighIns, trainingSessions
    case dayStates
    case meals, trainingProfiles, coachState, coachThread
    /// The pictures sent to the coach: a JPEG each in the file envelope, never changed (`CoachPhotos.swift`).
    case coachPhotos
    case screenDays, appState
    /// The food shelves of a person alone (`FoodShelves`, own home). Written only through `FirestoreFoodShelves`; never
    /// listened by the journal, whose shelves view reads them.
    case kitchenItems, mealPlans, dependents, foodSpend, shoppingLists, mealExtras
    /// M6's marked dates and Call it's weeks (`PatternRecords.swift`). Read whole through `allRecords`, never by the
    /// journal's window: a date marked years ago still marks its chart.
    case dateMarkers, calls

    /// Born sealed with nothing readable but owner, time and (urges) the habit: read as `SealedRecord`.
    public var bornSealed: Bool {
        switch self {
        case .urges, .checkIns, .moods, .weighIns, .trainingSessions, .dayStates: true
        case .meals, .trainingProfiles, .coachState, .coachThread: true
        case .screenDays, .appState: true
        case .dateMarkers, .calls: true
        case .kitchenItems, .mealPlans, .dependents, .foodSpend, .shoppingLists, .mealExtras: true
        case .vices, .activities, .dayNotes, .keys, .coachPhotos: false
        }
    }

    /// `Sealer.sealFile`'s envelope in `sealed`, not the field one.
    public var fileEnvelope: Bool { fileCap != nil }

    /// The largest plaintext bucket the rules accept in a file envelope; nil for a field envelope.
    public var fileCap: Int? {
        switch self {
        case .weighIns: 4096
        case .meals, .coachThread: 16384
        case .coachState, .appState: 262_144
        case .kitchenItems, .foodSpend: 4096
        case .dependents: 16384
        case .mealPlans, .mealExtras, .shoppingLists: 262_144
        case .coachPhotos: 524_288
        default: nil
        }
    }

    /// One document per person, under their uid.
    public var perPerson: Bool {
        [.trainingProfiles, .coachState, .appState, .keys, .shoppingLists].contains(self)
    }

    /// One document per person, written whole only in a transaction over the `rev` it was read at.
    public var revChecked: Bool { self == .coachState || self == .appState }

    /// Listened whole or by window for as long as the journal is open. The conversation is read in pages by its
    /// own store instead.
    public var listened: Bool { bornSealed && self != .coachThread && !foodShelf && !patternRecord }

    /// Marked dates and calls: read whole by the patterns model, not cut to the journal's window by its listener.
    public var patternRecord: Bool { self == .dateMarkers || self == .calls }

    /// Read and written as `FoodShelves`, not as journal records.
    public var foodShelf: Bool {
        [.kitchenItems, .mealPlans, .dependents, .foodSpend, .shoppingLists, .mealExtras].contains(self)
    }
}

/// What master's `firestore.rules` accept for one collection. The single source the writers, the table test and the
/// emulator rules test read: a create carries `createRequired` and nothing outside `createAllowed`; an update
/// changes nothing outside `updateAllowed`.
public struct CollectionRule: Sendable {
    public let createRequired: Set<String>
    public let createAllowed: Set<String>
    public let updateAllowed: Set<String>
    /// Legacy plaintext content fields the rules list, removed in the same update that writes the envelope
    /// (`sealedAlone`).
    public let legacyContent: [String]
    /// Writes stamp `updatedAt` with the server's time, which the delta read's cursor relies on.
    public let stamped: Bool
    /// The document's own `sealed` field envelope is bound to `{collection}/{id}`.
    public let fieldEnvelope: Bool
    /// Read and written by `ownerID`; `keys` is addressed by the uid instead.
    public let ownedByField: Bool
}

public enum CollectionTable {
    public static func rule(_ c: StoreCollection) -> CollectionRule {
        switch c {
        case .vices:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt", "archived"],
                createAllowed: ["sealed", "ownerID", "createdAt", "archived"],
                updateAllowed: [
                    "name", "unit", "archived", "category", "unitLabel", "unitSingular", "costPerUnit", "currency",
                    "lineAmount", "linePeriod", "sealed",
                ],
                legacyContent: [
                    "name", "unit", "category", "unitLabel", "unitSingular", "costPerUnit", "currency", "lineAmount",
                    "linePeriod",
                ],
                stamped: false, fieldEnvelope: true, ownedByField: true)
        case .activities:
            CollectionRule(
                createRequired: ["viceID", "quantity", "ownerID", "createdAt", "sealed"],
                createAllowed: ["viceID", "quantity", "ownerID", "createdAt", "amount", "sealed", "updatedAt"],
                updateAllowed: ["quantity", "createdAt", "amount", "triggers", "sealed", "updatedAt"],
                legacyContent: ["triggers"],
                stamped: true, fieldEnvelope: true, ownedByField: true)
        case .dayNotes:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "day", "createdAt"],
                createAllowed: ["sealed", "ownerID", "day", "createdAt", "updatedAt"],
                updateAllowed: ["sealed", "updatedAt"],
                legacyContent: [],
                stamped: true, fieldEnvelope: true, ownedByField: true)
        case .urges:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "viceID", "createdAt"],
                createAllowed: ["sealed", "ownerID", "viceID", "createdAt"],
                updateAllowed: ["sealed"], legacyContent: [], stamped: false, fieldEnvelope: true, ownedByField: true)
        case .checkIns:
            // Never changed once written: a re-answer deletes and creates.
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: [], legacyContent: [], stamped: false, fieldEnvelope: true, ownedByField: true)
        case .coachState, .appState:
            // Written only through `Writes.revState`: `rev` is 1 on create and rises by one on each update.
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt", "rev"],
                createAllowed: ["sealed", "ownerID", "createdAt", "rev"],
                updateAllowed: ["sealed", "rev"], legacyContent: [], stamped: false, fieldEnvelope: false,
                ownedByField: true)
        case .mealPlans:
            // `createdAt` is the plan's Monday at local midnight; `ticks`, a second file envelope, only ever arrives
            // by an update.
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: ["sealed", "ticks"], legacyContent: [], stamped: false, fieldEnvelope: false,
                ownedByField: true)
        case .kitchenItems, .dependents, .foodSpend, .shoppingLists, .mealExtras:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: ["sealed"], legacyContent: [], stamped: false, fieldEnvelope: false, ownedByField: true)
        case .meals, .coachThread:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: ["sealed"], legacyContent: [], stamped: false, fieldEnvelope: false, ownedByField: true)
        case .moods, .trainingSessions, .trainingProfiles, .screenDays, .dateMarkers, .calls:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: ["sealed"], legacyContent: [], stamped: false, fieldEnvelope: true, ownedByField: true)
        case .weighIns:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: ["sealed"], legacyContent: [], stamped: false, fieldEnvelope: false, ownedByField: true)
        case .coachPhotos:
            CollectionRule(
                createRequired: ["sealed", "ownerID", "createdAt"], createAllowed: ["sealed", "ownerID", "createdAt"],
                updateAllowed: [], legacyContent: [], stamped: false, fieldEnvelope: false, ownedByField: true)
        case .dayStates:
            // `data-sync-and-sealing.md` section 8: the born-sealed set plus plaintext `day`. Unstamped, unlike
            // day notes: the rules refuse `updatedAt`.
            CollectionRule(
                createRequired: ["sealed", "ownerID", "day", "createdAt"],
                createAllowed: ["sealed", "ownerID", "day", "createdAt"],
                updateAllowed: ["sealed"],
                legacyContent: [], stamped: false, fieldEnvelope: true, ownedByField: true)
        case .keys:
            CollectionRule(
                createRequired: ["keyID", "wrapped", "createdAt", "saved", "cardDismissed"],
                createAllowed: ["keyID", "wrapped", "createdAt", "saved", "cardDismissed"],
                // The rules check the whole record on update as on create.
                updateAllowed: ["keyID", "wrapped", "createdAt", "saved", "cardDismissed"],
                legacyContent: [],
                stamped: false, fieldEnvelope: false, ownedByField: false)
        }
    }

    /// The field names a write breaks the rules with; empty when it fits.
    public static func violations(_ w: DocumentWrite) -> [String] {
        let r = rule(w.collection)
        let names = Set(w.fields.map(\.name))
        switch w.op {
        case .create:
            return (r.createRequired.subtracting(names).map { "missing \($0)" }
                + names.subtracting(r.createAllowed).map { "extra \($0)" }
                + w.fields.filter { if case .delete = $0.value { true } else { false } }.map { "delete \($0.name)" })
                .sorted()
        case .update:
            return names.subtracting(r.updateAllowed).map { "extra \($0)" }.sorted()
        case .delete:
            return w.fields.isEmpty ? [] : ["fields on a delete"]
        }
    }
}

public enum WriteValue: Equatable, Sendable {
    case value(StoredValue)
    /// The server's time when the write lands.
    case serverTime
    case delete
}

public enum WriteOp: String, Sendable, Codable {
    case create, update, delete
}

/// One document write, before it reaches Firestore. Every write the store makes is one of these, built only by
/// `Writes`, so the table test and the rules test see exactly what the app sends.
public struct DocumentWrite: Equatable, Sendable {
    public let collection: StoreCollection
    public let id: String
    public let op: WriteOp
    public let fields: [(name: String, value: WriteValue)]

    package init(collection: StoreCollection, id: String, op: WriteOp, fields: [(name: String, value: WriteValue)]) {
        self.collection = collection
        self.id = id
        self.op = op
        self.fields = fields
    }

    public var path: String { "\(collection.rawValue)/\(id)" }

    public subscript(name: String) -> WriteValue? { fields.first { $0.name == name }?.value }

    public static func == (a: DocumentWrite, b: DocumentWrite) -> Bool {
        a.collection == b.collection && a.id == b.id && a.op == b.op && a.fields.count == b.fields.count
            && zip(a.fields, b.fields).allSatisfy { $0.name == $1.name && $0.value == $1.value }
    }
}
