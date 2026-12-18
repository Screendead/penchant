import Foundation
import Testing
import Wire

// 26-live-from-watch.json: what the iPhone makes of each event from the Watch, at and past every bound.

private func n<T: BinaryInteger>(_ v: T?) -> WireJSON { v.map { .int(Int64($0)) } ?? .null }
private func d(_ v: Double?) -> WireJSON { v.map { .double($0) } ?? .null }
private func s(_ v: String?) -> WireJSON { v.map { .string($0) } ?? .null }
private func b(_ v: Bool?) -> WireJSON { v.map { .bool($0) } ?? .null }

private func tree(_ e: LiveEvent) -> WireJSON {
    .object([
        "state": s(e.state?.rawValue), "sessionId": s(e.sessionId), "startedAtMs": n(e.startedAtMs),
        "startedOnWatch": b(e.startedOnWatch), "linked": b(e.linked),
        "sample": e.sample.map { .object(["atMs": n($0.atMs), "bpm": n($0.bpm), "kcal": d($0.kcal)]) } ?? .null,
        "command": e.command.map {
            .object(["kind": s($0.kind.rawValue), "sessionId": .null, "bpm": n($0.bpm), "atMs": n($0.atMs)])
        } ?? .null,
        "summary": e.summary.map {
            .object([
                "sessionId": s($0.sessionId), "saved": .bool($0.saved), "lengthSeconds": n($0.lengthSeconds),
                "avgBpm": n($0.avgBpm), "peakBpm": n($0.peakBpm), "kcal": d($0.kcal),
            ])
        } ?? .null,
        "failed": .bool(e.failed), "problem": s(e.problem?.rawValue),
    ])
}

@Test func liveFromWatchVectors() throws {
    let cases = try vectors("26-live-from-watch.json")
    #expect(cases.count == 36)
    for c in cases {
        let name = c["name"]?.string ?? "?"
        let event = LiveEvent.read(try #require(c["input"]))
        let expected = try #require(c["event"])
        if expected.isNull {
            #expect(event == nil, "\(name)")
        } else {
            #expect(same(event.map(tree), expected), "\(name)")
        }
    }
}
