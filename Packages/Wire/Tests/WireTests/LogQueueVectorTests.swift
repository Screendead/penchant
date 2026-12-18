import Foundation
import Testing
import Wire

// 25-log-queue.json: the frozen app's widget and Watch log queue, read entry by entry, handed back for removal, and
// which logs are ready at a moment.

private func log(_ j: WireJSON) throws -> QueuedLog {
    try #require(QueuedLog.decodeAll(Data(try JSONEncoder().encode([AnyJSON(j)]))).first)
}

/// Encodes a WireJSON back to text, for the test's own inputs.
private struct AnyJSON: Encodable {
    let json: WireJSON
    init(_ json: WireJSON) { self.json = json }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch json {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a.map(AnyJSON.init))
        case .object(let o): try c.encode(o.mapValues(AnyJSON.init))
        }
    }
}

@Test func logQueueVectors() throws {
    let cases = try vectors("25-log-queue.json")
    #expect(cases.count == 13)
    for c in cases {
        let name = c["name"]?.string ?? "?"
        switch c["kind"]?.string {
        case "decode":
            let decoded = QueuedLog.decodeAll(try text(c["text"]))
            #expect(same(try tree(decoded), c["decoded"]), "\(name)")
        case "removeLogs":
            let logs = QueuedLog.decodeAll(try text(c["text"]))
            #expect(same(try tree(logs), c["value"]), "\(name)")
            // The frozen Swift queue removes an entry only when every key matches its own encoding.
            #expect(try JSONDecoder().decode([QueuedLog].self, from: try text(c["text"])) == logs, "\(name)")
        case "readyLogs":
            let queue = try (c["queue"]?.list ?? []).map(log)
            let writeNow = Set((c["writeNow"]?.list ?? []).compactMap(\.string))
            let r = QueuedLog.ready(
                queue, uid: try #require(c["uid"]?.string), nowMs: try #require(c["nowMs"]?.int64),
                writeNow: writeNow)
            #expect(r.ready.map(\.key) == (c["ready"]?.list ?? []).compactMap(\.string), "\(name)")
            #expect(r.cancelled.map(\.key) == (c["cancelled"]?.list ?? []).compactMap(\.string), "\(name)")
            #expect(r.nextMs == c["nextMs"]?.int64, "\(name)")
        default:
            Issue.record("unknown kind in \(name)")
        }
    }
}
