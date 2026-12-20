import CryptoKit
import Foundation

/// A Firestore value as a backup carries it.
public indirect enum StoredValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case timestamp(seconds: Int64, nanoseconds: Int64)
    case bytes(Data)
    case array([StoredValue])
    case map(StoredFields)

    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var bytes: Data? { if case .bytes(let b) = self { b } else { nil } }
}

/// A document's fields in their stored order.
public typealias StoredFields = [(key: String, value: StoredValue)]

public struct StoredDocument: Equatable, Sendable {
    public var id: String
    public var data: StoredFields

    public init(id: String, data: StoredFields) {
        self.id = id
        self.data = data
    }

    public subscript(field: String) -> StoredValue? { data.first { $0.key == field }?.value }

    public static func == (a: StoredDocument, b: StoredDocument) -> Bool {
        a.id == b.id && sameFields(a.data, b.data)
    }
}

func sameFields(_ a: StoredFields, _ b: StoredFields) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.value == $1.value }
}

extension StoredValue {
    public static func == (a: StoredValue, b: StoredValue) -> Bool {
        switch (a, b) {
        case (.null, .null): true
        case (.bool(let x), .bool(let y)): x == y
        case (.int(let x), .int(let y)): x == y
        case (.double(let x), .double(let y)): x == y
        case (.string(let x), .string(let y)): x == y
        case (.timestamp(let s1, let n1), .timestamp(let s2, let n2)): s1 == s2 && n1 == n2
        case (.bytes(let x), .bytes(let y)): x == y
        case (.array(let x), .array(let y)): x == y
        case (.map(let x), .map(let y)): sameFields(x, y)
        default: false
        }
    }
}

/// The backup's tagged JSON for Firestore values: `$timestamp` `[seconds, nanoseconds]`, `$bytes` base64,
/// `$map` for a nested map. Everything else is itself.
public enum BackupTags {
    public static func encode(_ fields: StoredFields) -> JSONObject {
        JSONObject(entries: fields.map { ($0.key, encode($0.value)) })
    }

    public static func encode(_ value: StoredValue) -> JSONValue {
        switch value {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .int(i)
        case .double(let d): .double(d)
        case .string(let s): .string(s)
        case .timestamp(let s, let n): .object(JSONObject(["$timestamp": .array([.int(s), .int(n)])]))
        case .bytes(let b): .object(JSONObject(["$bytes": .string(b.base64EncodedString())]))
        case .array(let a): .array(a.map(encode))
        case .map(let m): .object(JSONObject(["$map": .object(encode(m))]))
        }
    }

    public static func decode(_ fields: JSONObject) throws(BackupFailure) -> StoredFields {
        var out = StoredFields()
        for (k, v) in fields { out.append((k, try decode(v))) }
        return out
    }

    public static func decode(_ value: JSONValue) throws(BackupFailure) -> StoredValue {
        switch value {
        case .null: return .null
        case .bool(let b): return .bool(b)
        case .int(let i): return .int(i)
        case .double(let d): return .double(d)
        case .string(let s): return .string(s)
        case .array(let a):
            var out = [StoredValue]()
            for v in a { out.append(try decode(v)) }
            return .array(out)
        case .object(let o):
            // Dart's map patterns, in its order; other keys beside the tag do not stop a match.
            if case .array(let pair)? = o["$timestamp"], pair.count == 2, case .int(let s) = pair[0],
                case .int(let n) = pair[1]
            {
                return .timestamp(seconds: s, nanoseconds: n)
            }
            if case .string(let b)? = o["$bytes"] {
                guard let data = Data(base64Encoded: b) else { throw .modified }
                return .bytes(data)
            }
            if case .object(let m)? = o["$map"] { return .map(try decode(m)) }
            throw .modified
        }
    }
}

public enum BackupFailure: String, Error, Equatable, Sendable {
    /// Not a Penchant backup, or its fixed header is unreadable.
    case notABackup
    /// Written by a newer build, in a format this one cannot read.
    case newerFormat
    /// Shorter than its header says.
    case incomplete
    /// Its checksum does not match.
    case damaged
    /// The recovery key does not open the key it carries.
    case wrongRecoveryKey
    /// The key it carries opens but is not the key its header names.
    case keyMismatch
    /// The key opened but the sealed body does not, or its contents are not well formed.
    case modified
}

public struct BackupHeader: Equatable, Sendable {
    public var createdAtMs: Int64
    public var uid: String
    public var keyID: String
    public var wrapped: Data
    public var bodyLength: Int

    public init(createdAtMs: Int64, uid: String, keyID: String, wrapped: Data, bodyLength: Int) {
        self.createdAtMs = createdAtMs
        self.uid = uid
        self.keyID = keyID
        self.wrapped = wrapped
        self.bodyLength = bodyLength
    }
}

public struct HouseholdBackup: Equatable, Sendable {
    public var hid: String
    public var keyID: String
    public var wrapped: Data
    public var summary: Data?
    public var shelves: [(name: String, documents: [StoredDocument])]

    public init(hid: String, keyID: String, wrapped: Data, summary: Data?, shelves: [(name: String, documents: [StoredDocument])]) {
        self.hid = hid
        self.keyID = keyID
        self.wrapped = wrapped
        self.summary = summary
        self.shelves = shelves
    }

    public static func == (a: HouseholdBackup, b: HouseholdBackup) -> Bool {
        a.hid == b.hid && a.keyID == b.keyID && a.wrapped == b.wrapped && a.summary == b.summary
            && sameCollections(a.shelves, b.shelves)
    }
}

public typealias BackupCollections = [(name: String, documents: [StoredDocument])]

func sameCollections(_ a: BackupCollections, _ b: BackupCollections) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.name == $1.name && $0.documents == $1.documents }
}

public struct OpenedBackup: Sendable {
    public var header: BackupHeader
    public var version: UInt8
    /// In memory only, to open documents at their original paths. Never stored, never made this account's key.
    public var journalKey: JournalKey
    public var collections: BackupCollections
    /// Empty in a format 1 file.
    public var households: [HouseholdBackup]
    /// Collections the old app does not know; empty in any file it wrote.
    public var more: BackupCollections = []
    /// The body's plaintext, as opened.
    public var payload: Data
}

/// The backup file, as `docs/backup-format.md` and the Flutter code: `PNCHNTBK`, a version byte, a 4-byte
/// header length, the header JSON, the body (a file envelope under the journal key whose associated data is
/// everything before it), then SHA-256 of all of that. Writes format 2; reads 1 and 2.
public enum BackupFile {
    public static let magic = Data("PNCHNTBK".utf8)
    public static let version: UInt8 = 2
    public static let oldestVersion: UInt8 = 1
    static let fixed = 8 + 1 + 4
    static let checksumLength = 32
    static let maxHeader = 4096

    /// Everything that needs no key: magic, version, lengths and checksum.
    public static func readHeader(_ file: Data) throws(BackupFailure) -> BackupHeader {
        let f = Data(file)
        for i in 0..<magic.count where i >= f.count || f[i] != magic[i] { throw .notABackup }
        guard f.count >= fixed else { throw .incomplete }
        let fileVersion = f[magic.count]
        guard fileVersion <= version else { throw .newerFormat }
        guard fileVersion >= oldestVersion else { throw .notABackup }
        let headerLength = headerLengthOf(f)
        guard headerLength <= maxHeader else { throw .notABackup }
        guard f.count >= fixed + headerLength else { throw .incomplete }
        let header = try parseHeader(f.subdata(in: fixed..<fixed + headerLength))
        let expected = fixed + headerLength + header.bodyLength + checksumLength
        guard f.count >= expected else { throw .incomplete }
        guard f.count == expected else { throw .damaged }
        let stated = f.subdata(in: expected - checksumLength..<expected)
        let actual = Data(SHA256.hash(data: f.subdata(in: 0..<expected - checksumLength)))
        guard stated == actual else { throw .damaged }
        return header
    }

    static func headerLengthOf(_ f: Data) -> Int {
        Int(f[9]) << 24 | Int(f[10]) << 16 | Int(f[11]) << 8 | Int(f[12])
    }

    static func parseHeader(_ bytes: Data) throws(BackupFailure) -> BackupHeader {
        guard let json = (try? JSON.decode(bytes))?.object,
            case .int(let createdAt)? = json["createdAt"],
            let uid = json["uid"]?.string, !uid.isEmpty,
            let keyID = json["keyID"]?.string,
            let wrappedText = json["wrapped"]?.string,
            case .int(let bodyLength)? = json["bodyLength"], bodyLength > Sealer.overhead,
            let wrapped = Data(base64Encoded: wrappedText)
        else { throw .notABackup }
        // A length past any file reads as incomplete, as in Dart, without overflowing the sum after it.
        return BackupHeader(
            createdAtMs: createdAt, uid: uid, keyID: keyID, wrapped: wrapped, bodyLength: Int(min(bodyLength, Int64(Int32.max))))
    }

    public static func open(_ file: Data, recoveryKey: RecoveryKey) throws(BackupFailure) -> OpenedBackup {
        let f = Data(file)
        let header = try readHeader(f)
        let key: JournalKey
        do {
            key = try JournalKey.unwrap(header.wrapped, recoveryKey: recoveryKey, uid: header.uid)
        } catch {
            throw .wrongRecoveryKey
        }
        guard key.keyID == header.keyID else { throw .keyMismatch }
        let bodyStart = fixed + headerLengthOf(f)
        let payload: Data
        do {
            payload = try Sealer.unpadFile(
                key.sealer.open(f.subdata(in: bodyStart..<bodyStart + header.bodyLength), aad: f.subdata(in: 0..<bodyStart)))
        } catch {
            throw .modified
        }
        guard let json = (try? JSON.decode(payload))?.object, let collections = json["collections"]?.object else {
            throw .modified
        }
        var households = [HouseholdBackup]()
        switch json["households"] {
        case nil, .null?: break
        case .array(let list)?:
            for item in list {
                guard let h = item.object, let hid = h["hid"]?.string, let keyID = h["keyID"]?.string,
                    let wrappedText = h["wrapped"]?.string, let wrapped = Data(base64Encoded: wrappedText),
                    let shelves = h["collections"]?.object
                else { throw .modified }
                var summary: Data?
                if case .string(let s)? = h["summary"] {
                    guard let d = Data(base64Encoded: s) else { throw .modified }
                    summary = d
                }
                households.append(
                    HouseholdBackup(hid: hid, keyID: keyID, wrapped: wrapped, summary: summary, shelves: try decodeCollections(shelves)))
            }
        default: throw .modified
        }
        var more = BackupCollections()
        switch json["more"] {
        case nil, .null?: break
        case .object(let o)?: more = try decodeCollections(o)
        default: throw .modified
        }
        return OpenedBackup(
            header: header, version: f[magic.count], journalKey: key, collections: try decodeCollections(collections),
            households: households, more: more, payload: payload)
    }

    static func decodeCollections(_ json: JSONObject) throws(BackupFailure) -> BackupCollections {
        var out = BackupCollections()
        for (name, value) in json {
            guard let docs = value.array else { throw .modified }
            var list = [StoredDocument]()
            for d in docs {
                guard let doc = d.object, let id = doc["id"]?.string, let data = doc["data"]?.object else { throw .modified }
                list.append(StoredDocument(id: id, data: try BackupTags.decode(data)))
            }
            out.append((name, list))
        }
        return out
    }

    /// Every collection the old app's restore accepts under `collections`; it refuses a file naming any other there.
    /// Its body decoder reads only `collections` and `households`, so anything newer travels under `more`.
    public static let oldAppCollections: Set<String> = [
        "activities", "vices", "dayNotes", "urges", "checkIns", "moods", "trainingProfiles", "trainingSessions",
        "coachState", "coachMessages", "meals", "weighIns", "kitchenItems", "mealPlans", "foodSpend", "dependents",
    ]

    /// Never in a backup: half a megabyte a photo, and the file is held whole in memory.
    public static let leftOut: Set<String> = ["coachPhotos"]

    /// Splits a journal's collections into what the old app restores and what only this app does, dropping photos.
    public static func split(_ all: BackupCollections) -> (collections: BackupCollections, more: BackupCollections) {
        let kept = all.filter { !leftOut.contains($0.name) }
        return (kept.filter { oldAppCollections.contains($0.name) }, kept.filter { !oldAppCollections.contains($0.name) })
    }

    /// The body's plaintext, as Dart's `jsonEncode` writes it. `more` is written only when it holds something, so a
    /// file with nothing new is the old app's byte for byte.
    public static func payload(collections: BackupCollections, households: [HouseholdBackup], more: BackupCollections = []) -> Data {
        var body = JSONObject()
        body["collections"] = .object(encodeCollections(collections))
        body["households"] = .array(
            households.map { h in
                var o = JSONObject()
                o["hid"] = .string(h.hid)
                o["keyID"] = .string(h.keyID)
                o["wrapped"] = .string(h.wrapped.base64EncodedString())
                if let s = h.summary { o["summary"] = .string(s.base64EncodedString()) }
                o["collections"] = .object(encodeCollections(h.shelves))
                return .object(o)
            })
        if !more.isEmpty { body["more"] = .object(encodeCollections(more)) }
        return JSON.encode(body)
    }

    static func encodeCollections(_ collections: BackupCollections) -> JSONObject {
        var out = JSONObject()
        for (name, docs) in collections {
            out[name] = .array(docs.map { .object(JSONObject(["id": .string($0.id), "data": .object(BackupTags.encode($0.data))])) })
        }
        return out
    }

    /// A format 2 file. `wrapped` is the server's key record's wrapped copy of `journalKey`.
    public static func write(
        uid: String, journalKey: JournalKey, wrapped: Data, collections: BackupCollections,
        households: [HouseholdBackup] = [], more: BackupCollections = [], createdAtMs: Int64
    ) -> Data {
        write(uid: uid, journalKey: journalKey, wrapped: wrapped, collections: collections, households: households,
              more: more, createdAtMs: createdAtMs, nonce: AES.GCM.Nonce())
    }

    static func write(
        uid: String, journalKey: JournalKey, wrapped: Data, collections: BackupCollections,
        households: [HouseholdBackup], more: BackupCollections = [], createdAtMs: Int64, nonce: AES.GCM.Nonce
    ) -> Data {
        precondition(collections.allSatisfy { oldAppCollections.contains($0.name) }, "the old app refuses the file")
        let payload = payload(collections: collections, households: households, more: more)
        let bodyLength = Sealer.overhead + Sealer.fileBucket(payload.count)
        let header = JSON.encode(
            JSONObject([
                "createdAt": .int(createdAtMs),
                "uid": .string(uid),
                "keyID": .string(journalKey.keyID),
                "wrapped": .string(wrapped.base64EncodedString()),
                "bodyLength": .int(Int64(bodyLength)),
            ]))
        var length = UInt32(header.count).bigEndian
        let prefix = magic + Data([version]) + Data(bytes: &length, count: 4) + header
        let body = journalKey.sealer.seal(Sealer.padFile(payload), aad: prefix, nonce: nonce)
        precondition(body.count == bodyLength)
        let unchecked = prefix + body
        return unchecked + Data(SHA256.hash(data: unchecked))
    }
}

/// One document a restore writes, created whole at its new path.
public struct RestoreWrite: Equatable, Sendable {
    public var collection: String
    public var id: String
    public var fields: StoredFields

    public static func == (a: RestoreWrite, b: RestoreWrite) -> Bool {
        a.collection == b.collection && a.id == b.id && sameFields(a.fields, b.fields)
    }
}

public enum RestoreSkip: String, Error, CaseIterable, Sendable {
    case earlierKey, habitMissing, noTime, badAmount, badDay, tooLong

    /// "3 sealed with an earlier key"
    public var words: String {
        switch self {
        case .earlierKey: "sealed with an earlier key"
        case .habitMissing: "whose habit isn't in the file"
        case .noTime: "with no time"
        case .badAmount: "with an amount that can't be right"
        case .badDay: "with a day that can't be read"
        case .tooLong: "too long to seal"
        }
    }
}

public struct RestorePlan: Sendable {
    /// In `BackupRestore.restorable` order, then `restorableMore`: habits first, since the rules check an entry's habit
    /// and cannot see a habit written in the same batch.
    public var writes: [RestoreWrite]
    public var skipped: [RestoreSkip: Int]
    /// Documents written without fields today's rules have no place for.
    public var trimmed: Int = 0

    public func ids(_ collection: String) -> Set<String> {
        Set(writes.lazy.filter { $0.collection == collection }.map(\.id))
    }

    /// What a run still has to write after `existing`, the ids the account already holds per collection: those of an
    /// earlier run of this plan, cut short, are left as they are. Throws when any other document is there.
    public func checked(against existing: [String: Set<String>]) throws(RestoreNotEmpty)
        -> (plan: RestorePlan, alreadyThere: Int)
    {
        var foreign: [String: Int] = [:]
        for (collection, there) in existing {
            let mine = ids(collection)
            let others = there.filter { !mine.contains($0) }.count
            if others > 0 { foreign[collection] = others }
        }
        guard foreign.isEmpty else { throw RestoreNotEmpty(counts: foreign) }
        let remaining = writes.filter { !(existing[$0.collection]?.contains($0.id) ?? false) }
        return (RestorePlan(writes: remaining, skipped: skipped, trimmed: trimmed), writes.count - remaining.count)
    }
}

/// The account holds documents that are not this backup's. `counts` is per collection.
public struct RestoreNotEmpty: Error, Equatable, Sendable {
    public var counts: [String: Int]
}

/// The old app's restore (`lib/backup/restore.dart` on master), and this app's own collections from `more`. Each document is opened
/// with the backup's key at its old path and sealed again with this account's key at its new one; the backup's key is
/// never kept. Ids a document's content holds of other documents are renamed as those documents are.
public enum BackupRestore {
    static let fileSealed: Set<String> = [
        "coachState", "meals", "weighIns", "kitchenItems", "mealPlans", "foodSpend", "dependents", "appState",
        "shoppingLists", "mealExtras",
    ]
    public static let restorable = [
        "vices", "activities", "dayNotes", "urges", "checkIns", "moods", "trainingProfiles", "trainingSessions",
        "coachState", "coachMessages", "meals", "weighIns", "kitchenItems", "mealPlans", "foodSpend", "dependents",
    ]
    /// What this build restores from `more`, after everything the old app restores.
    public static let restorableMore = [
        "dayStates", "screenDays", "appState", "shoppingLists", "mealExtras", "dateMarkers", "calls",
    ]

    /// The plaintext fields each collection's create rules take beside `sealed` and `ownerID`.
    static let structuralFields: [String: Set<String>] = [
        "vices": ["createdAt", "archived"], "activities": ["viceID", "quantity", "createdAt", "amount"],
        "dayNotes": ["day", "createdAt"], "urges": ["viceID", "createdAt"], "coachState": ["createdAt", "rev"],
        "dayStates": ["day", "createdAt"], "appState": ["createdAt", "rev"],
    ]

    /// `contentFields` in `lib/data/sealed.dart` on master: what a legacy plaintext document's content is, in order.
    static let contentFields: [String: [String]] = [
        "vices": [
            "name", "unit", "category", "unitLabel", "unitSingular", "costPerUnit", "currency", "lineAmount",
            "linePeriod", "strengthUnit", "servingMl", "abv", "drinkGrams", "caffeineMg",
        ],
        "activities": [
            "triggers", "urge", "note", "zone", "writtenAt", "loggedVia", "followUpQuestion", "followUpQuote",
            "followUpAnswer", "abv", "caffeineMg",
        ],
        "dayNotes": ["text", "triggers", "followUpQuestion", "followUpQuote", "followUpAnswer"],
        "urges": ["strength", "zone", "outcome", "outcomeAt"],
        "checkIns": ["strength", "promptedAt", "zone", "answeredVia"],
        "moods": [
            "kind", "feelings", "cantSay", "span", "day", "about", "via", "prompted", "promptKind", "promptedAt", "odds",
            "activity", "vocab", "note", "zone",
        ],
        "trainingProfiles": [
            "gate", "screenedAt", "startedOn", "birthYear", "restingHr", "bodyKg", "trainAtMinute", "weekdays",
            "equipment", "cardio", "notify", "coachSeesHealth", "pacingFrom", "pacingSeen", "startWeek",
            "coachHealthSeen", "liftsInPounds", "kit",
        ],
        "trainingSessions": [
            "sessionKey", "plannedFor", "outcome", "loggedAt", "effort", "feltAfter", "feltNextDay", "feltNextDayAt",
            "note", "zone", "served", "ref", "makesUp", "results", "hr", "fb", "br", "t0", "tl",
        ],
    ]

    /// `HouseholdShelf` on master, in its order, with the own collection each lands in. Batches join the coach
    /// state's foods; settings stay with the household.
    static let shelves: [(shelf: String, collection: String?)] = [
        ("kitchenItems", "kitchenItems"), ("mealPlans", "mealPlans"), ("dependents", "dependents"),
        ("batches", nil), ("settings", nil),
    ]

    /// What in `backup` this build cannot restore, by collection name. A restore refuses the whole file while this is
    /// not empty, so nothing is dropped unseen.
    public static func unsupported(_ backup: OpenedBackup) -> [String] {
        backup.collections.filter { !$0.documents.isEmpty && !restorable.contains($0.name) }.map(\.name)
            + backup.more.filter { !$0.documents.isEmpty && !restorableMore.contains($0.name) }.map(\.name)
    }

    public static func plan(_ backup: OpenedBackup, destinationUid: String, destination: Sealer) -> RestorePlan {
        let sourceUid = backup.header.uid
        let source = backup.journalKey.sealer
        let renames = RestoreRenames(sourceUid: sourceUid, destinationUid: destinationUid)
        func restoredID(_ collection: String, _ docID: String, day: String? = nil) -> String {
            RestoreID.of(collection: collection, docID: docID, day: day, sourceUid: sourceUid, destinationUid: destinationUid)
        }
        func reseal(_ collection: String, _ bytes: Data, id: String) -> StoredValue {
            let renamed =
                switch collection {
                case "coachState": renames.stateBytes(bytes)
                case "meals": renames.mealBytes(bytes)
                default: bytes
                }
            return .bytes(destination.sealFile(renamed, context: SealContext.document(collection, id)))
        }
        var habitIDs: [String: String] = [:]
        var writes: [String: [RestoreWrite]] = [:]
        var skipped: [RestoreSkip: Int] = [:]
        var trimmed = 0
        let queue = restorable.map { name in (name, backup.collections.first { $0.name == name }?.documents ?? []) }
            + restorableMore.map { name in (name, backup.more.first { $0.name == name }?.documents ?? []) }
        for (name, documents) in queue {
            for doc in documents {
                do throws(RestoreSkip) {
                    var file: Data?
                    var from = name
                    if fileSealed.contains(name) {
                        file = try openFile(doc, context: SealContext.document(name, doc.id), source)
                        // A tap's meal has its entry's id.
                        if name == "meals", RestoreRenames.isTap(try? JSON.decode(file!)) { from = "activities" }
                    }
                    // A person's list is under their uid; a plan's extras follow the plan's new id.
                    let id =
                        name == "shoppingLists"
                        ? destinationUid : restoredID(name == "mealExtras" ? "mealPlans" : from, doc.id, day: doc["day"]?.string)
                    var fields = try structural(name, doc, habitIDs)
                    fields.append(("ownerID", .string(destinationUid)))
                    if let file {
                        fields.append(("sealed", reseal(name, file, id: id)))
                    } else {
                        var content = try content(name, doc, source)
                        if name == "moods" { content = renames.mood(content) }
                        if name == "dayStates" { content = renames.dayState(content) }
                        if name == "dateMarkers" { content = renames.dateMarker(content) }
                        if name == "calls" { content = renames.weekCalls(content) }
                        guard let sealed = try? destination.sealFields(content, context: SealContext.document(name, id))
                        else { throw .tooLong }
                        fields.append(("sealed", .bytes(sealed)))
                    }
                    let known = Set(["ownerID", "sealed", "updatedAt"]).union(structuralFields[name] ?? ["createdAt"])
                        .union(contentFields[name] ?? [])
                    if doc.data.contains(where: { !known.contains($0.key) }) { trimmed += 1 }
                    writes[name, default: []].append(RestoreWrite(collection: name, id: id, fields: fields))
                    if name == "vices" { habitIDs[doc.id] = id }
                } catch {
                    skipped[error, default: 0] += 1
                }
            }
        }

        // The household's kitchen and plans land in this account's own, never back in the household: the uid is new
        // and the other member's copy is newer. A move keeps every id, so the first household's copy of one wins.
        // What the member brought in lands over the own document it came from, and once their bring-in finished an
        // own kitchen item the household no longer holds is left out, as a copy out on leaving does.
        var landed = Set<String>()
        var own: [String: StoredDocument] = [:]
        for shelf in ["kitchenItems", "dependents"] {
            for doc in backup.collections.first(where: { $0.name == shelf })?.documents ?? [] {
                own["\(shelf)/\(HouseholdIDs.broughtIn(uid: sourceUid, shelf: shelf, sourceID: doc.id))"] = doc
            }
        }
        var heldItems = Set<String>()
        var batches: [JSONValue] = []
        var broughtIn = false
        for h in backup.households {
            let household = openHousehold(h, backup)
            if let household, Self.broughtIn(h, household, sourceUid: sourceUid) { broughtIn = true }
            for (shelf, collection) in shelves {
                let documents = h.shelves.first { $0.name == shelf }?.documents ?? []
                for doc in documents where !landed.contains("\(shelf)/\(doc.id)") {
                    do throws(RestoreSkip) {
                        if shelf == "batches" {
                            guard let household else { throw .earlierKey }
                            let bytes = try openFile(
                                doc, context: SealContext.householdDocument(hid: h.hid, shelf: shelf, id: doc.id), household)
                            if let food = try? JSON.decode(bytes), food.object != nil { batches.append(food) }
                            landed.insert("\(shelf)/\(doc.id)")
                            continue
                        }
                        guard let collection else { continue }
                        guard let household else { throw .earlierKey }
                        guard let createdAt = doc["createdAt"], case .timestamp = createdAt else { throw .noTime }
                        let file = try openFile(
                            doc, context: SealContext.householdDocument(hid: h.hid, shelf: shelf, id: doc.id), household)
                        let from = own["\(shelf)/\(doc.id)"]
                        let id = from.map { restoredID(collection, $0.id) } ?? restoredID("households/\(shelf)", doc.id)
                        if from != nil {
                            writes[collection]?.removeAll { $0.id == id }
                            if shelf == "kitchenItems" { heldItems.insert(id) }
                        }
                        writes[collection, default: []].append(
                            RestoreWrite(
                                collection: collection, id: id,
                                fields: [
                                    ("createdAt", createdAt), ("ownerID", .string(destinationUid)),
                                    ("sealed", reseal(collection, file, id: id)),
                                ]))
                        landed.insert("\(shelf)/\(doc.id)")
                    } catch {
                        skipped[error, default: 0] += 1
                    }
                }
            }
        }
        if broughtIn {
            let ownItems = Set(own.filter { $0.key.hasPrefix("kitchenItems/") }.values.map { restoredID("kitchenItems", $0.id) })
            writes["kitchenItems"]?.removeAll { ownItems.contains($0.id) && !heldItems.contains($0.id) }
        }

        // The household's batches join the restored account's saved foods, first, as the most recently used: a
        // state holding the most foods keeps the first it reads and drops the rest.
        if !batches.isEmpty, let stateDoc = backup.collections.first(where: { $0.name == "coachState" })?.documents.first,
            let state = writes["coachState"]?.first,
            let bytes = try? openFile(stateDoc, context: SealContext.document("coachState", stateDoc.id), source),
            var json = (try? JSON.decode(bytes))?.object
        {
            func nameOf(_ food: JSONValue) -> String {
                food.object?["name"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            }
            let shared = Set(batches.map(nameOf))
            json["foods"] = .array(batches + (json["foods"]?.array ?? []).filter { !shared.contains(nameOf($0)) })
            var fields = state.fields
            if let i = fields.firstIndex(where: { $0.key == "sealed" }) {
                fields[i].value = reseal("coachState", JSON.encode(json), id: state.id)
            }
            writes["coachState"]![0] = RestoreWrite(collection: state.collection, id: state.id, fields: fields)
        }
        return RestorePlan(
            writes: (restorable + restorableMore).flatMap { writes[$0] ?? [] }, skipped: skipped, trimmed: trimmed)
    }

    static func openFile(_ doc: StoredDocument, context: String, _ key: Sealer) throws(RestoreSkip) -> Data {
        guard let envelope = doc["sealed"]?.bytes, let bytes = try? key.openFile(envelope, context: context) else {
            throw .earlierKey
        }
        return bytes
    }

    /// The household key from the member's wrap, opened with the backup's journal key; nil when it will not open or is
    /// not the household's.
    static func openHousehold(_ h: HouseholdBackup, _ backup: OpenedBackup) -> Sealer? {
        guard let key = try? HouseholdKey.unwrap(h.wrapped, journalKey: backup.journalKey, hid: h.hid, uid: backup.header.uid),
            key.keyID == h.keyID
        else { return nil }
        return key.sealer
    }

    /// Whether the backed-up household lists `sourceUid` in `settings/broughtIn`.
    static func broughtIn(_ h: HouseholdBackup, _ household: Sealer, sourceUid: String) -> Bool {
        guard let doc = h.shelves.first(where: { $0.name == "settings" })?.documents.first(where: { $0.id == "broughtIn" })
        else { return false }
        guard let envelope = doc["sealed"]?.bytes,
            let bytes = try? household.openFile(
                envelope, context: SealContext.householdDocument(hid: h.hid, shelf: "settings", id: doc.id)),
            let members = (try? JSON.decode(bytes))?.object?["members"]?.array
        else { return false }
        return members.contains(.string(sourceUid))
    }

    static func structural(_ c: String, _ doc: StoredDocument, _ habitIDs: [String: String]) throws(RestoreSkip) -> StoredFields {
        guard let createdAt = doc["createdAt"], case .timestamp = createdAt else { throw .noTime }
        func habit() throws(RestoreSkip) -> StoredValue {
            guard let old = doc["viceID"]?.string, let new = habitIDs[old] else { throw .habitMissing }
            return .string(new)
        }
        switch c {
        case "vices":
            return [("createdAt", createdAt), ("archived", .bool(doc["archived"] == .bool(true)))]
        case "activities":
            guard case .int(let q)? = doc["quantity"], q >= 1 else { throw .badAmount }
            var out: StoredFields = [("viceID", try habit()), ("quantity", .int(q)), ("createdAt", createdAt)]
            switch doc["amount"] {
            case nil, .null?: break
            case .int(let a)? where a > 0: out.append(("amount", .int(a)))
            case .double(let a)? where a > 0: out.append(("amount", .double(a)))
            default: throw .badAmount
            }
            return out
        case "dayNotes":
            guard let day = doc["day"]?.string, day.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil else { throw .badDay }
            return [("day", .string(day)), ("createdAt", createdAt)]
        case "urges":
            return [("viceID", try habit()), ("createdAt", createdAt)]
        case "dayStates":
            guard let day = doc["day"]?.string, isDayKey(day) else { throw .badDay }
            return [("day", .string(day)), ("createdAt", createdAt)]
        case "coachState", "appState":
            // The rules create a state only at rev 1.
            return [("createdAt", createdAt), ("rev", .int(1))]
        default:
            return [("createdAt", createdAt)]
        }
    }

    /// A sealed document's content passed on whole, so fields this build does not know survive; a legacy plaintext
    /// one's content fields, with the category the old app's first-launch migrator would guess for a habit.
    static func content(_ c: String, _ doc: StoredDocument, _ source: Sealer) throws(RestoreSkip) -> JSONObject {
        if let envelope = doc["sealed"]?.bytes {
            guard let opened = try? source.openFields(envelope, context: SealContext.document(c, doc.id)) else {
                throw .earlierKey
            }
            return opened
        }
        var out = JSONObject()
        for field in contentFields[c] ?? [] {
            guard let value = doc[field] else { continue }
            // Dart's jsonEncode refuses a timestamp or bytes, and the old app skips the document.
            guard let json = plain(value) else { throw .tooLong }
            out[field] = json
        }
        if c == "vices", doc["category"] == nil, let name = doc["name"]?.string {
            out["category"] = .string(guessCategory(name).rawValue)
        }
        return out
    }

    static func plain(_ v: StoredValue) -> JSONValue? {
        switch v {
        case .null: return .null
        case .bool(let b): return .bool(b)
        case .int(let i): return .int(i)
        case .double(let d): return .double(d)
        case .string(let s): return .string(s)
        case .timestamp, .bytes: return nil
        case .array(let a):
            var out = [JSONValue]()
            for x in a {
                guard let j = plain(x) else { return nil }
                out.append(j)
            }
            return .array(out)
        case .map(let m):
            var out = JSONObject()
            for (k, x) in m {
                guard let j = plain(x) else { return nil }
                out[k] = j
            }
            return .object(out)
        }
    }

    /// `guessCategory` in `lib/data/category.dart` on master: matched at the start of a word of the name, ignoring
    /// case, first hit wins. A word character is Dart's non-unicode `\w`, [A-Za-z0-9_], counted in UTF-16 units.
    static let categoryKeywords: [(String, HabitCategory)] = [
        ("alcohol", .alcohol), ("booze", .alcohol), ("beer", .alcohol), ("wine", .alcohol), ("spirit", .alcohol),
        ("cocktail", .alcohol), ("coffee", .caffeine), ("espresso", .caffeine), ("caffeine", .caffeine),
        ("energy", .caffeine), ("tea", .caffeine), ("cigar", .nicotine), ("nicotine", .nicotine), ("vape", .nicotine),
        ("smok", .nicotine), ("tobacco", .nicotine), ("snus", .nicotine), ("cannabis", .cannabis),
        ("marijuana", .cannabis), ("weed", .cannabis), ("joint", .cannabis), ("sweet", .food), ("sugar", .food),
        ("snack", .food), ("junk food", .food), ("takeaway", .food), ("chocolate", .food), ("gambl", .gambling),
        ("betting", .gambling), ("casino", .gambling), ("lottery", .gambling),
    ]

    public static func guessCategory(_ name: String) -> HabitCategory {
        let lower = Array(name.lowercased().utf16)
        func isWord(_ u: UInt16) -> Bool {
            (u >= 0x30 && u <= 0x39) || (u >= 0x41 && u <= 0x5A) || (u >= 0x61 && u <= 0x7A) || u == 0x5F
        }
        for (keyword, category) in categoryKeywords {
            let k = Array(keyword.utf16)
            guard lower.count >= k.count else { continue }
            for i in 0...(lower.count - k.count) where i == 0 || !isWord(lower[i - 1]) {
                if Array(lower[i..<i + k.count]) == k { return category }
            }
        }
        return .other
    }
}
