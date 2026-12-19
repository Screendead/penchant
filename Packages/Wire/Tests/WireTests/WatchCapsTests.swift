import Foundation
import Testing

@testable import Wire

/// The application context the phone sends: `context` at version 1 beside the new keys, as an older Watch reads it.
@Suite struct WatchCapsTests {
    private let context = WatchContext(
        uid: "u1", day: "2026-12-19",
        habits: [WatchContext.Habit(id: "wine", name: "Wine", unitOne: "glass", unitOther: "glasses", slot: 1, style: "ring", today: 2)],
        received: ["AAAAAAAAAAAAAAAAAAAA"])
    private let extras = WatchExtras(
        caps: [WatchExtras.checkInCap], checkIn: DueCheckIn(id: "c1", promptedAt: 1_797_674_000, closesAt: 1_797_677_000),
        theme: "terminal")

    private func sent() throws -> [String: Any] {
        let merged = context.dictionary.merging(extras.dictionary) { kept, _ in kept }
        // WatchConnectivity takes property-list types only; this is the trip it makes.
        let data = try PropertyListSerialization.data(fromPropertyList: merged, format: .binary, options: 0)
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test func anOlderWatchReadsTheContextAndIgnoresTheNewKeys() throws {
        let received = try sent()
        #expect(WatchContext(dictionary: received) == context)
        #expect(Set(received.keys) == [WatchContext.key, WatchExtras.capsKey, WatchExtras.checkInKey, WatchExtras.themeKey])
    }

    @Test func theExtrasSurviveTheTrip() throws {
        #expect(WatchExtras(dictionary: try sent()) == extras)
    }

    @Test func aPhoneWithNoCapsOffersNothing() {
        let old = WatchExtras(dictionary: context.dictionary)
        #expect(old.caps.isEmpty)
        #expect(old.checkIn == nil)
        #expect(old.theme == "paper")
    }

    @Test func anotherContextVersionIsDropped() throws {
        var newer = context
        newer.version = 2
        let dictionary: [String: Any] = [WatchContext.key: try JSONEncoder().encode(newer)]
        #expect(WatchContext(dictionary: dictionary) == nil)
    }

    @Test func eachSideRefusesTheOthersOp() {
        let answer = WatchCheckInAnswer(id: "c1", uid: "u1", answer: 3, at: 1_797_674_100)
        #expect(WatchMessage(dictionary: answer.dictionary) == nil)
        let log = WatchMessage(op: .log, id: "AAAAAAAAAAAAAAAAAAAA", uid: "u1", viceID: "wine", at: 1_797_674_100)
        #expect(WatchCheckInAnswer(dictionary: log.dictionary) == nil)
        #expect(WatchCheckInAnswer(dictionary: answer.dictionary) == answer)
        #expect(WatchMessage(dictionary: log.dictionary) == log)
    }

    @Test func anAnswerOutsideThePhonesChoicesIsRefused() {
        var raw = WatchCheckInAnswer(id: "c1", uid: "u1", answer: 3, at: 1_797_674_100).dictionary
        raw["answer"] = 6
        #expect(WatchCheckInAnswer(dictionary: raw) == nil)
    }
}
