import Foundation
import Testing

@testable import Store

@Suite struct DiagTests {
    @Test func everyCodeHasAnAreaAndAUniqueWireName() {
        #expect(Set(DiagCode.allCases.map(\.wire)).count == DiagCode.allCases.count)
        for code in DiagCode.allCases {
            #expect(DiagArea(rawValue: String(code.wire.prefix { $0 != "." })) != nil, "\(code.wire)")
        }
        #expect(DiagCode.writeRejected.area == .writes)
        #expect(DiagCode.eraseStep.area == .account)
    }

    @Test func noSentenceFitsInAValue() {
        #expect(DiagValue.reason(checking: "permission-denied") == .reason("permission-denied"))
        #expect(DiagValue.reason(checking: "two glasses of wine") == .reason("?"))
        #expect(DiagValue.id(checking: "aB3_-") == .id("aB3_-"))
        #expect(DiagValue.id(checking: "a/b") == .id("?"))
        #expect(DiagValue.id(checking: String(repeating: "a", count: 65)) == .id("?"))
        let event = DiagEvent(at: Date(), code: .writeRejected, values: ["collection": .reason("activities"), "Bad key": .int(1)])
        #expect(event.values.keys.sorted() == ["collection"])
    }

    @Test func theRingsKeepTheNewestAndTimingsNeverPushFailuresOut() {
        var rings = DiagRings()
        let start = Date(timeIntervalSince1970: 1_797_000_000)
        for i in 0..<(DiagRings.eventCap + 5) { rings.record(DiagEvent(at: start.addingTimeInterval(Double(i)), code: .writeRejected, values: ["n": .int(i)])) }
        for i in 0..<(DiagRings.timingCap + 50) { rings.record(DiagEvent(at: start.addingTimeInterval(Double(i)), code: .coachOpen)) }
        #expect(rings.events.count == DiagRings.eventCap)
        #expect(rings.events.first?.values["n"] == .int(5))
        #expect(rings.timings.count == DiagRings.timingCap)
        #expect(rings.recent(200, area: .writes).count == 200)
        #expect(rings.recent(200, area: .writes).first?.values["n"] == .int(DiagRings.eventCap + 4))
        rings.prune(now: start.addingTimeInterval(DiagRings.keptFor + 1000))
        #expect(rings.events.count == DiagRings.eventCap + 5 - 1000)
        #expect(rings.events.first?.values["n"] == .int(1000))
    }

    @Test func aStateBundleCarriesNoFullSection() {
        let sections = JSONObject(["events": .array([]), "full.journal": .array([])])
        func bundle(_ scope: DiagScope) -> JSONObject? {
            DiagBundle.envelope(
                version: "2.0", build: "200", os: "ios", osVersion: "27.2", createdAt: Date(timeIntervalSince1970: 0),
                utcOffsetMinutes: 0, scope: scope, sections: sections
            ).object
        }
        #expect(bundle(.state)?["sections"]?.object?.keys == ["events"])
        #expect(bundle(.full)?["sections"]?.object?.keys == ["events", "full.journal"])
        #expect(bundle(.state)?["schemaVersion"] == .int(1))
        #expect(bundle(.state)?.keys == ["schemaVersion", "app", "platform", "createdAt", "utcOffsetMinutes", "scope", "sections"])
    }

    @Test func eventsReachTheSinkOnceSet() {
        final class Box: @unchecked Sendable { var seen: [DiagCode] = [] }
        let box = Box()
        Diag.setSink { box.seen.append($0.code) }
        Diag.event(.exportStarted)
        Diag.setSink(nil)
        Diag.event(.exportFinished)
        #expect(box.seen == [.exportStarted])
    }

    @Test func theLogFileHasTheFrozenAppsShape() throws {
        var rings = DiagRings()
        let at = Date(timeIntervalSince1970: 1_797_000_000.5)
        rings.record(DiagEvent(at: at, code: .writeRejected, values: ["code": .reason("permission-denied"), "n": .int(2)], run: "r1", seq: 1))
        rings.record(DiagEvent(at: at, code: .coachOpen, values: ["ms": .milliseconds(40)], run: "r1", seq: 2))
        rings.record(DiagEvent(at: at, code: .exportStarted, run: "r0", seq: 9))
        let runs = ["r1": DiagRun(build: "212", startedAt: at), "gone": DiagRun(build: nil, startedAt: at)]
        let json = DiagLogFile.json(rings, runs: runs)
        let o = try #require(json.object)
        #expect(o.keys == ["v", "runs", "events", "timings"])
        #expect(o["v"] == .int(1))
        #expect(o["runs"]?.object?.keys == ["r1"])
        #expect(o["runs"]?.object?["r1"]?.object?["at"] == .int(1_797_000_000_500))
        let first = try #require(o["events"]?.array?.first?.object)
        #expect(first.keys == ["t", "c", "r", "s", "f"])
        #expect(first["c"] == .string("writes.rejected"))
        #expect(first["f"]?.object?["code"] == .string("permission-denied"))
        #expect(o["events"]?.array?.last?.object?["f"] == nil)
        #expect(o["timings"]?.array?.count == 1)

        let read = try #require(DiagLogFile.read(try JSON.decode(JSON.encode(json))))
        #expect(read.events.count == 3)
        #expect(read.events[0].values["n"] == .int(2))
        #expect(read.runs["r1"]?.build == "212")
        #expect(DiagLogFile.read(.object(JSONObject(["v": .int(2)]))) == nil)
    }

    @Test func aMergeKeepsOneCopyOfEachEvent() {
        let at = Date(timeIntervalSince1970: 1_797_000_000)
        var rings = DiagRings()
        rings.record(DiagEvent(at: at.addingTimeInterval(10), code: .healthSync, run: "now", seq: 1))
        let file = [
            DiagEvent(at: at, code: .writeRejected, run: "before", seq: 4),
            DiagEvent(at: at.addingTimeInterval(10), code: .healthSync, run: "now", seq: 1),
        ]
        rings.merge(file)
        rings.merge(file)
        #expect(rings.events.map(\.code) == [.writeRejected, .healthSync])
    }

    @Test func aFullDocumentReadsBackToItsTypes() {
        let document = StoredDocument(
            id: "d1",
            data: [
                ("ownerID", .string("u")), ("createdAt", .timestamp(seconds: 10, nanoseconds: 5)),
                ("sealed", .bytes(Data([1, 2]))), ("quantity", .int(2)),
            ])
        let opened = JSONObject(["text": .string("note"), "odd": .object(JSONObject(["$ts": .int(1)]))])
        let data = DiagDocument.data(document, opened: opened)
        #expect(data.keys == ["ownerID", "createdAt", "quantity", "text", "odd"])
        #expect(data["createdAt"] == .object(JSONObject(["$ts": .array([.int(10), .int(5)])])))
        #expect(data["odd"] == .object(JSONObject(["$map": .object(JSONObject(["$ts": .int(1)]))])))
        #expect(DiagDocument.data(document, opened: nil)["sealed"] == .object(JSONObject(["$bytes": .string("AQI=")])))
        #expect(DiagDocument.value(StoredValue.double(.infinity)) == .object(JSONObject(["$double": .string("Infinity")])))
    }
}
