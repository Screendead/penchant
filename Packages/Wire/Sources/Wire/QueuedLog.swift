import Foundation

/// A log a widget, control or the Watch queued in the frozen app's App Group `LogQueue` for the app to write. The
/// rebuild keeps no queue of its own (the store's outbox replaces it), so this reads what the frozen app left.
public struct QueuedLog: Codable, Equatable, Sendable {
    public enum Op: String, Codable, Sendable {
        /// Record one of `viceID` at `createdAt`.
        case log
        /// Delete the entry with this id: an Undo after the log was written.
        case delete
    }

    public static let viaWatch = "watch"
    /// The widget offers Undo for 5 s; a log is written only after that and a margin.
    public static let holdMs: Int64 = 7000

    public var op: Op
    public var id: String
    public var uid: String
    public var viceID: String
    /// The tap in milliseconds since the epoch; fractional from the Watch.
    public var createdAt: Double
    /// `watch` for a log from the Apple Watch; absent, a widget's.
    public var via: String?

    public init(op: Op, id: String, uid: String, viceID: String, createdAt: Double, via: String? = nil) {
        self.op = op
        self.id = id
        self.uid = uid
        self.viceID = viceID
        self.createdAt = createdAt
        self.via = via
    }

    /// Its place in a set of queue entries: a log and its delete share an id.
    public var key: String { "\(op.rawValue):\(id)" }

    /// The queue's JSON, skipping any entry this version cannot read; not a list, nothing.
    public static func decodeAll(_ data: Data) -> [QueuedLog] {
        guard case .array(let entries) = WireJSON.parse(data) else { return [] }
        return entries.compactMap(read)
    }

    static func read(_ json: WireJSON) -> QueuedLog? {
        guard case .object = json,
            let op = json["op"]?.string.flatMap(Op.init),
            let id = json["id"]?.string, !id.isEmpty,
            let uid = json["uid"]?.string,
            let viceID = json["viceID"]?.string, !viceID.isEmpty,
            let createdAt = json["createdAt"]?.number
        else { return nil }
        return QueuedLog(op: op, id: id, uid: uid, viceID: viceID, createdAt: createdAt, via: json["via"]?.string)
    }

    /// `uid`'s logs old enough to write at `nowMs`, in queue order; the logs cancelled by their own delete (both
    /// halves, even inside the hold); and when the next one held back falls due. A log whose id is in `writeNow` is
    /// ready inside its hold.
    public static func ready(_ logs: [QueuedLog], uid: String, nowMs: Int64, writeNow: Set<String> = [])
        -> (ready: [QueuedLog], cancelled: [QueuedLog], nextMs: Int64?)
    {
        let mine = logs.filter { $0.uid == uid }
        let deleted = Set(mine.filter { $0.op == .delete }.map(\.id))
        let logged = Set(mine.filter { $0.op == .log }.map(\.id))
        let both = deleted.intersection(logged)
        var ready: [QueuedLog] = []
        var cancelled: [QueuedLog] = []
        var next: Int64?
        for log in mine {
            if both.contains(log.id) {
                cancelled.append(log)
                continue
            }
            let due = (roundedInt64(log.createdAt) ?? 0) &+ holdMs
            if log.op == .delete || due <= nowMs || writeNow.contains(log.id) {
                ready.append(log)
            } else if next == nil || due < next! {
                next = due
            }
        }
        return (ready, cancelled, next)
    }
}
