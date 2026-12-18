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

    public var path: String { "\(collection.rawValue)/\(id)" }
}

public enum RefusalCode: String, Sendable, Equatable {
    /// The server's rules refused the write.
    case refusedByServer
    /// The document an update or delete names is not on the server.
    case missing
    /// After the queue drained, a created document is not on the server: refused while this app was not running.
    case notLanded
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
    public func append(_ w: DocumentWrite, action: String) throws -> LedgerLine {
        let sequence = lock.withLock { () -> Int64 in
            defer { next += 1 }
            return next
        }
        let line = LedgerLine(sequence: sequence, collection: w.collection, id: w.id, op: w.op, action: action)
        let body = JSON.encode(
            JSONObject([
                "v": .int(1), "collection": .string(w.collection.rawValue), "id": .string(w.id),
                "op": .string(w.op.rawValue), "action": .string(action),
            ]))
        let sealed = sealer.sealFile(body, context: context(sequence))
        let final = directory.appendingPathComponent(String(sequence))
        let temporary = directory.appendingPathComponent(".\(sequence).tmp")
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
        return line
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
            return LedgerLine(sequence: sequence, collection: c, id: id, op: op, action: o["action"]?.string ?? "")
        }
    }

    /// Sign-out and erase: nothing of the person's stays on the device.
    public func erase() throws {
        try FileManager.default.removeItem(at: directory)
    }
}
