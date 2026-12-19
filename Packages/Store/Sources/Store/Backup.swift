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
    /// Habits first: the rules check an entry's habit, and cannot see a habit written in the same batch.
    public var writes: [RestoreWrite]
    public var skipped: [RestoreSkip: Int]
}

/// The old app's restore (`lib/backup/restore.dart` on master), and `dayStates` from `more`. Each document is opened
/// with the backup's key at its old path and sealed again with this account's key at its new one; the backup's key is
/// never kept. Ids a document's content holds of other documents are renamed as those documents are.
public enum BackupRestore {
    static let fieldSealed: Set<String> = [
        "vices", "activities", "dayNotes", "urges", "checkIns", "moods", "trainingProfiles", "trainingSessions",
        "coachMessages", "dayStates",
    ]
    static let fileSealed: Set<String> = [
        "coachState", "meals", "weighIns", "kitchenItems", "mealPlans", "foodSpend", "dependents",
    ]
    /// The old app's order: habits first, since the rules check an entry's habit and cannot see one written in the
    /// same batch.
    public static let restorable = [
        "vices", "activities", "dayNotes", "urges", "checkIns", "moods", "trainingProfiles", "trainingSessions",
        "coachState", "coachMessages", "meals", "weighIns", "kitchenItems", "mealPlans", "foodSpend", "dependents",
    ]
    /// What this build restores from `more`, after everything the old app restores.
    public static let restorableMore = ["dayStates"]

    /// What in `backup` this build cannot restore yet, by collection name ("households" for a household's shelves).
    /// A restore refuses the whole file while this is not empty, so nothing is dropped unseen.
    public static func unsupported(_ backup: OpenedBackup) -> [String] {
        var out = backup.collections.filter { !$0.documents.isEmpty && !restorable.contains($0.name) }.map(\.name)
        out += backup.more.filter { !$0.documents.isEmpty && !restorableMore.contains($0.name) }.map(\.name)
        if backup.households.contains(where: { $0.shelves.contains { !$0.documents.isEmpty } }) { out.append("households") }
        return out
    }

    public static func plan(_ backup: OpenedBackup, destinationUid: String, destination: Sealer) -> RestorePlan {
        let sourceUid = backup.header.uid
        let source = backup.journalKey.sealer
        let renames = RestoreRenames(sourceUid: sourceUid, destinationUid: destinationUid)
        var habitIDs: [String: String] = [:]
        var writes: [RestoreWrite] = []
        var skipped: [RestoreSkip: Int] = [:]
        let queue = restorable.map { name in (name, backup.collections.first { $0.name == name }?.documents ?? []) }
            + restorableMore.map { name in (name, backup.more.first { $0.name == name }?.documents ?? []) }
        for (name, documents) in queue {
            for doc in documents {
                do throws(RestoreSkip) {
                    var file: Data?
                    var from = name
                    if fileSealed.contains(name) {
                        guard let envelope = doc["sealed"]?.bytes,
                            let bytes = try? source.openFile(envelope, context: SealContext.document(name, doc.id))
                        else { throw .earlierKey }
                        file = bytes
                        // A tap's meal has its entry's id.
                        if name == "meals", RestoreRenames.isTap(try? JSON.decode(bytes)) { from = "activities" }
                    }
                    let id = RestoreID.of(
                        collection: from, docID: doc.id, day: doc["day"]?.string, sourceUid: sourceUid,
                        destinationUid: destinationUid)
                    var fields = try structural(name, doc, habitIDs)
                    fields.append(("ownerID", .string(destinationUid)))
                    let context = SealContext.document(name, id)
                    if let file {
                        let bytes =
                            switch name {
                            case "coachState": renames.stateBytes(file)
                            case "meals": renames.mealBytes(file)
                            default: file
                            }
                        fields.append(("sealed", .bytes(destination.sealFile(bytes, context: context))))
                    } else {
                        var content = try content(name, doc, source)
                        if name == "moods" { content = renames.mood(content) }
                        if name == "dayStates" { content = renames.dayState(content) }
                        guard let sealed = try? destination.sealFields(content, context: context) else { throw .tooLong }
                        fields.append(("sealed", .bytes(sealed)))
                    }
                    writes.append(RestoreWrite(collection: name, id: id, fields: fields))
                    if name == "vices" { habitIDs[doc.id] = id }
                } catch {
                    skipped[error, default: 0] += 1
                }
            }
        }
        return RestorePlan(writes: writes, skipped: skipped)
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
            guard let day = doc["day"]?.string, day.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else { throw .badDay }
            return [("day", .string(day)), ("createdAt", createdAt)]
        case "urges":
            return [("viceID", try habit()), ("createdAt", createdAt)]
        case "dayStates":
            guard let day = doc["day"]?.string, isDayKey(day) else { throw .badDay }
            return [("day", .string(day)), ("createdAt", createdAt)]
        case "coachState":
            // The rules create a state only at rev 1.
            return [("createdAt", createdAt), ("rev", .int(1))]
        default:
            return [("createdAt", createdAt)]
        }
    }

    /// A sealed document's content passed on whole, so fields this build does not know survive; a legacy plaintext
    /// one's content fields as stored.
    static func content(_ c: String, _ doc: StoredDocument, _ source: Sealer) throws(RestoreSkip) -> JSONObject {
        if let envelope = doc["sealed"] {
            guard let bytes = envelope.bytes, let opened = try? source.openFields(bytes, context: SealContext.document(c, doc.id))
            else { throw .earlierKey }
            return opened
        }
        let legacy = StoreCollection(rawValue: c).map { CollectionTable.rule($0).legacyContent } ?? []
        return BackupTags.encode(doc.data.filter { legacy.contains($0.key) })
    }
}
