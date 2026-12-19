import Foundation
import Testing

@testable import Wire

/// fixtures/known-answers/28-watch-context.json, made by compiling the frozen app's own WatchModel.swift beside this
/// package (tools/known-answers-watch/generate.sh). An installed Watch app can lag its phone, so each side must read
/// what the other sends in both directions.
@Suite struct FrozenWatchVectorTests {
    private func cases() throws -> [[String: Any]] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("fixtures/known-answers/28-watch-context.json")
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        let top = try #require(raw as? [String: Any])
        return try #require(top["cases"] as? [[String: Any]])
    }

    private func named(_ name: String) throws -> [String: Any] {
        let all = try cases()
        return try #require(all.first { $0["name"] as? String == name }, "\(name)")
    }

    private func dictionary(_ c: [String: Any]) throws -> [String: Any] {
        let text = try #require(c["plistB64"] as? String)
        let data = try #require(Data(base64Encoded: text))
        let raw = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(raw as? [String: Any])
    }

    private func context(_ read: Any?) throws -> WatchContext {
        let r = try #require(read as? [String: Any])
        let habits = try #require(r["habits"] as? [[String: Any]]).map {
            WatchContext.Habit(
                id: $0["id"] as! String, name: $0["name"] as! String, unitOne: $0["unitOne"] as! String,
                unitOther: $0["unitOther"] as! String, slot: Int32($0["slot"] as! Int), style: $0["style"] as! String,
                today: ($0["today"] as! NSNumber).doubleValue)
        }
        return WatchContext(uid: r["uid"] as? String, day: r["day"] as! String, habits: habits, received: r["received"] as! [String])
    }

    /// The frozen Watch read the context, new keys and all, as this phone means it; this phone still sends exactly
    /// those keys and values.
    @Test func theFrozenWatchReadsTheContextBesideTheNewKeys() throws {
        let c = try named("phone context with the new keys")
        let sent = try dictionary(c)
        let frozenRead = try context(c["frozenWatchReads"])
        #expect(WatchContext(dictionary: sent) == frozenRead)
        #expect(Set(sent.keys) == [WatchContext.key, WatchExtras.capsKey, WatchExtras.checkInKey, WatchExtras.themeKey])
        #expect(Set(sent.keys) == Set(c["keys"] as! [String]))

        let extras = WatchExtras(dictionary: sent)
        #expect(extras.caps == [WatchExtras.checkInCap])
        #expect(extras.theme == "terminal")
        let now = frozenRead.dictionary.merging(extras.dictionary) { kept, _ in kept }
        #expect(Set(now.keys) == Set(sent.keys))
        #expect(WatchExtras(dictionary: now) == extras)
        #expect(WatchContext(dictionary: now) == frozenRead)
    }

    @Test func aPhoneWithNothingNewSendsTheContextAlone() throws {
        let c = try named("phone context with no new keys")
        let sent = try dictionary(c)
        #expect(Array(sent.keys) == [WatchContext.key])
        #expect(WatchContext(dictionary: sent) == (try context(c["frozenWatchReads"])))
    }

    @Test func theFrozenPhonesContextReads() throws {
        let c = try named("frozen phone's context")
        let text = try #require(c["contextB64"] as? String)
        let data = try #require(Data(base64Encoded: text))
        #expect(WatchContext(dictionary: [WatchContext.key: data]) == (try context(c["frozenWatchReads"])))
    }

    /// The frozen Watch sends `at` in milliseconds; in memory it is seconds.
    @Test func theFrozenWatchsMessagesRead() throws {
        for name in ["frozen watch's log", "frozen watch's undo"] {
            let c = try named(name)
            let sent = try dictionary(c)
            let message = try #require(WatchMessage(dictionary: sent), "\(name)")
            let read = try #require(c["frozenPhoneReads"] as? [String: Any])
            #expect(message.op.rawValue == read["op"] as? String)
            #expect(message.id == read["id"] as? String)
            #expect(message.uid == read["uid"] as? String)
            #expect(message.viceID == read["viceID"] as? String)
            #expect(message.at == (read["atMs"] as! NSNumber).doubleValue / 1000)
            #expect(message.date == Date(timeIntervalSince1970: 1_768_904_100.25))
        }
    }

    /// The frozen phone reads this Watch's log at the right moment, and refuses its check-in answer.
    @Test func theFrozenPhoneReadsThisWatchsMessages() throws {
        let log = try named("rebuild watch's log")
        let read = try #require(log["frozenPhoneReads"] as? [String: Any])
        let message = WatchMessage(op: .log, id: "AbCdEfGhIjKlMnOpQrSt", uid: "owner-uid", viceID: "wine", at: 1_768_904_100.25)
        #expect(message.dictionary["at"] as? Double == (read["atMs"] as! NSNumber).doubleValue)
        #expect(NSDictionary(dictionary: message.dictionary).isEqual(to: try dictionary(log)))

        let answer = try named("rebuild watch's check-in answer")
        #expect(answer["frozenPhoneReads"] is NSNull)
        #expect(WatchMessage(dictionary: try dictionary(answer)) == nil)
        #expect(WatchCheckInAnswer(dictionary: try dictionary(answer)) != nil)
    }
}
