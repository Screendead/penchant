import CryptoKit
import Foundation

/// One write the store has issued and not yet seen settled. The write itself waits in Firestore's own queue, which
/// survives a quit (M0 probe); the line is what lets a later launch tell a write the server refused from one it took.
public struct LedgerLine: Equatable, Sendable {
    public let sequence: Int64
    public let collection: StoreCollection
    public let id: String
    public let op: WriteOp
    /// The action that made the write, so a refusal can be named in words.
    public let action: String
    /// For an update of a document this phone was showing: what it replaced. Nil: nothing can be told from the server.
    public var replaced: Replaced? = nil

    /// The fields an update writes and a fingerprint of what they held before it. A server that still holds exactly
    /// that never took the update.
    public struct Replaced: Equatable, Sendable {
        public let fields: [String]
        public let was: String

        public init(fields: [String], was: String) {
            self.fields = fields
            self.was = was
        }

        /// Nil when the update writes back what is already there, which nothing on the server could tell apart.
        public init?(_ write: DocumentWrite, over document: StoredDocument) {
            guard write.op == .update else { return nil }
            var after = document
            var fields: [String] = []
            for f in write.fields {
                switch f.value {
                case .serverTime: continue
                case .value(let v):
                    after.data.removeAll { $0.key == f.name }
                    after.data.append((f.name, v))
                case .delete: after.data.removeAll { $0.key == f.name }
                }
                fields.append(f.name)
            }
            let was = Self.fingerprint(document, fields)
            guard !fields.isEmpty, was != Self.fingerprint(after, fields) else { return nil }
            self.init(fields: fields, was: was)
        }

        public func stillThere(in document: StoredDocument) -> Bool { Self.fingerprint(document, fields) == was }

        static func fingerprint(_ document: StoredDocument, _ fields: [String]) -> String {
            let values = JSONObject(entries: fields.sorted().map { ($0, document[$0].map(BackupTags.encode) ?? .null) })
            return SHA256.hash(data: JSON.encode(values)).map { String(format: "%02x", $0) }.joined()
        }
    }

    public var path: String { "\(collection.rawValue)/\(id)" }
}

public enum RefusalCode: String, Sendable, Equatable {
    /// The server's rules refused the write.
    case refusedByServer
    /// The document an update or delete names is not on the server.
    case missing
    /// After the queue drained, the server does not hold what the write left: refused while this app was not running.
    case notLanded
    /// A coach state change waited while another device changed the state first.
    case conflict
}

public struct Refusal: Equatable, Sendable {
    public let line: LedgerLine
    public let code: RefusalCode

    public init(line: LedgerLine, code: RefusalCode) {
        self.line = line
        self.code = code
    }
}

/// The ledger: one sealed file per line under the journal key, bound to `device-file/v1/{uid}/outbox/{sequence}`.
/// A line is written to a temporary name, synced and renamed, so a kill leaves whole lines or none.
public final class Outbox: @unchecked Sendable {
    public let directory: URL
    let uid: String
    let sealer: Sealer
    private let lock = NSLock()
    private var next: Int64

    public init(directory: URL, uid: String, sealer: Sealer) throws {
        self.directory = directory
        self.uid = uid
        self.sealer = sealer
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        next = 0
        next = (Self.sequences(in: directory).max() ?? 0) + 1
    }

    static func sequences(in directory: URL) -> [Int64] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).compactMap(Int64.init)
    }

    func context(_ sequence: Int64) -> String { SealContext.deviceFile(uid: uid, name: "outbox/\(sequence)") }

    @discardableResult
    public func append(_ w: DocumentWrite, action: String, replacing document: StoredDocument? = nil) throws -> LedgerLine {
        let sequence = lock.withLock { () -> Int64 in
            defer { next += 1 }
            return next
        }
        var line = LedgerLine(sequence: sequence, collection: w.collection, id: w.id, op: w.op, action: action)
        line.replaced = document.flatMap { LedgerLine.Replaced(w, over: $0) }
        var body = JSONObject([
            "v": .int(1), "collection": .string(w.collection.rawValue), "id": .string(w.id),
            "op": .string(w.op.rawValue), "action": .string(action),
        ])
        if let replaced = line.replaced {
            body["fields"] = .array(replaced.fields.map(JSONValue.string))
            body["was"] = .string(replaced.was)
        }
        try writeWhole(sealer.sealFile(JSON.encode(body), context: context(sequence)), name: String(sequence))
        return line
    }

    func writeWhole(_ sealed: Data, name: String) throws {
        let final = directory.appendingPathComponent(name)
        let temporary = directory.appendingPathComponent(".\(name).tmp")
        #if os(iOS) || os(watchOS)
            let protection: Data.WritingOptions = .completeFileProtectionUntilFirstUserAuthentication
        #else
            let protection: Data.WritingOptions = []
        #endif
        try sealed.write(to: temporary, options: protection)
        let handle = try FileHandle(forWritingTo: temporary)
        try handle.synchronize()
        try handle.close()
        guard rename(temporary.path, final.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    public func remove(_ sequence: Int64) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(String(sequence)))
    }

    /// Every whole line, oldest first. A line that will not open under this key is dropped: it cannot be named.
    public func lines() -> [LedgerLine] {
        Self.sequences(in: directory).sorted().compactMap { sequence in
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(String(sequence))),
                let opened = try? sealer.openFile(data, context: context(sequence)),
                let o = (try? JSON.decode(opened))?.object,
                let c = o["collection"]?.string.flatMap(StoreCollection.init(rawValue:)), let id = o["id"]?.string,
                let op = o["op"]?.string.flatMap(WriteOp.init(rawValue:))
            else { return nil }
            var line = LedgerLine(sequence: sequence, collection: c, id: id, op: op, action: o["action"]?.string ?? "")
            if let fields = o["fields"]?.array?.compactMap(\.string), let was = o["was"]?.string {
                line.replaced = LedgerLine.Replaced(fields: fields, was: was)
            }
            return line
        }
    }

    // MARK: Intents

    static let intentPrefix = "intent-"

    static func intentSequences(in directory: URL) -> [Int64] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).compactMap {
            $0.hasPrefix(intentPrefix) ? Int64($0.dropFirst(intentPrefix.count)) : nil
        }
    }

    func intentName(_ sequence: Int64) -> String { "\(Self.intentPrefix)\(sequence)" }

    /// Writes the intent for a coach state write durably, before the transaction is tried. Intent files have their
    /// own names, so `lines()` and `reconcile()` never see them.
    @discardableResult
    public func appendIntent(_ w: DocumentWrite, basedOn: Int64?, action: String, input: Data? = nil) throws
        -> CoachStateIntent
    {
        guard w.collection.revChecked, case .value(.bytes(let sealed))? = w["sealed"],
            case .value(.int(let rev))? = w["rev"]
        else { throw WriteRefusal.badShape }
        var createdAt: Timestamp?
        if case .value(.timestamp(let s, let n))? = w["createdAt"] { createdAt = Timestamp(seconds: s, nanoseconds: n) }
        let sequence = lock.withLock { () -> Int64 in
            let n = max(next, (Self.intentSequences(in: directory).max() ?? 0) + 1)
            next = n + 1
            return n
        }
        let intent = CoachStateIntent(
            sequence: sequence, collection: w.collection, id: w.id, action: action, basedOn: basedOn, rev: rev, sealed: sealed,
            createdAt: createdAt, input: input)
        try writeWhole(sealer.sealFile(JSON.encode(intent.json), context: context(intentName(sequence))), name: intentName(sequence))
        return intent
    }

    /// Every whole intent, oldest first.
    public func intents() -> [CoachStateIntent] {
        Self.intentSequences(in: directory).sorted().compactMap { sequence in
            let name = intentName(sequence)
            guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)),
                let opened = try? sealer.openFile(data, context: context(name)),
                let o = (try? JSON.decode(opened))?.object
            else { return nil }
            return CoachStateIntent(sequence: sequence, o)
        }
    }

    public func removeIntent(_ sequence: Int64) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(intentName(sequence)))
    }

    func context(_ name: String) -> String { SealContext.deviceFile(uid: uid, name: "outbox/\(name)") }

    /// Sign-out and erase: nothing of the person's stays on the device.
    public func erase() throws {
        try FileManager.default.removeItem(at: directory)
    }
}

/// A coach state or app state write waiting to land: the write as built (its envelope, `rev` and first `createdAt`), the `rev` it
/// was based on (nil: no document yet) and the action that made it. Drained one at a time, in order; each is based
/// on the one before it of the same collection.
public struct CoachStateIntent: Equatable, Sendable {
    public let sequence: Int64
    /// `coachState` or `appState`; an intent written before there were two is the coach state's.
    public let collection: StoreCollection
    /// The document id, the person's uid.
    public let id: String
    public let action: String
    public let basedOn: Int64?
    public let rev: Int64
    public let sealed: Data
    /// Set only on the first write, which creates the document.
    public let createdAt: Timestamp?
    /// The action's encoded input, when its caller passed one.
    public let input: Data?

    public var write: DocumentWrite {
        guard basedOn != nil else {
            let at = createdAt ?? .epoch
            return DocumentWrite(
                collection: collection, id: id, op: .create,
                fields: [
                    ("sealed", .value(.bytes(sealed))), ("ownerID", .value(.string(id))),
                    ("createdAt", .value(.timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds))),
                    ("rev", .value(.int(rev))),
                ])
        }
        return DocumentWrite(
            collection: collection, id: id, op: .update,
            fields: [("sealed", .value(.bytes(sealed))), ("rev", .value(.int(rev)))])
    }

    /// The line a refusal of this intent is reported under.
    public var line: LedgerLine {
        LedgerLine(sequence: sequence, collection: collection, id: id, op: basedOn == nil ? .create : .update, action: action)
    }

    var json: JSONValue {
        var o = JSONObject([
            "v": .int(1), "id": .string(id), "action": .string(action), "rev": .int(rev),
            "sealed": .string(sealed.base64EncodedString()),
        ])
        if collection != .coachState { o["collection"] = .string(collection.rawValue) }
        if let basedOn { o["basedOn"] = .int(basedOn) }
        if let createdAt { o["createdAt"] = .array([.int(createdAt.seconds), .int(createdAt.nanoseconds)]) }
        if let input { o["input"] = .string(input.base64EncodedString()) }
        return .object(o)
    }

    init(
        sequence: Int64, collection: StoreCollection = .coachState, id: String, action: String, basedOn: Int64?,
        rev: Int64, sealed: Data, createdAt: Timestamp?, input: Data?
    ) {
        self.sequence = sequence
        self.collection = collection
        self.id = id
        self.action = action
        self.basedOn = basedOn
        self.rev = rev
        self.sealed = sealed
        self.createdAt = createdAt
        self.input = input
    }

    init?(sequence: Int64, _ o: JSONObject) {
        guard let id = o["id"]?.string, let rev = o["rev"]?.int,
            let sealed = o["sealed"]?.string.flatMap({ Data(base64Encoded: $0) })
        else { return nil }
        let basedOn = o["basedOn"]?.int
        var createdAt: Timestamp?
        if case .array(let a)? = o["createdAt"], a.count == 2, let s = a[0].int, let n = a[1].int {
            createdAt = Timestamp(seconds: s, nanoseconds: n)
        }
        guard (basedOn == nil) == (createdAt != nil) else { return nil }
        let raw = o["collection"]?.string ?? StoreCollection.coachState.rawValue
        guard let collection = StoreCollection(rawValue: raw), collection.revChecked else { return nil }
        self.init(
            sequence: sequence, collection: collection, id: id, action: o["action"]?.string ?? "", basedOn: basedOn, rev: rev, sealed: sealed,
            createdAt: createdAt, input: o["input"]?.string.flatMap { Data(base64Encoded: $0) })
    }
}
