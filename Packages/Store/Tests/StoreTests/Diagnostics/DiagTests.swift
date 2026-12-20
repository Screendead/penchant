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
}
