import Foundation
import Store
import Testing

@testable import Actions

private func worst(extraText: Int = 0) -> ThreadMessage {
    let chart = JSONObject(["snapshot": .array(Array(repeating: .double(12345.678), count: 60))])
    let blocks = (0..<ThreadMessage.maxBlocks).map { i in
        ThreadMessage.Block(
            type: i == 0 ? "chart" : "receipt", id: "block-\(i)", alt: String(repeating: "é", count: 120),
            fields: i == 0 ? chart : JSONObject(["refs": .array([.string("activities/abcdefghijklmnopqrst")])]))
    }
    let actions = (0..<12).map { _ in JSONValue.object(JSONObject(["tool": .string("entry.log"), "input": .string(String(repeating: "x", count: 160))])) }
    return ThreadMessage(
        role: .coach, text: String(repeating: "€", count: ThreadMessage.maxText), answeredBy: "claude", ability: "talk",
        read: .object(JSONObject(["areas": .array([.string("habits"), .string("mood")])])), blocks: blocks,
        actions: actions, answers: "m-1")
}

@Test func theWorstCaseMessageFitsTheBoundWhole() throws {
    let m = worst()
    #expect(JSON.encode(m.json).count <= ThreadMessage.maxBytes)
    #expect(m.fitted() == m)
}

@Test func aMessageOverTheBoundDropsTheChartSnapshotFirst() throws {
    var m = worst()
    let pad = ThreadMessage.maxBytes - JSON.encode(m.json).count + 1
    m.rest = JSONObject(["pad": .string(String(repeating: "p", count: pad - 10))])
    while JSON.encode(m.json).count <= ThreadMessage.maxBytes { m.rest["pad"] = .string((m.rest["pad"]?.string ?? "") + "p") }
    #expect(JSON.encode(m.json).count == ThreadMessage.maxBytes + 1, "one byte over")
    let fitted = try #require(m.fitted())
    #expect(JSON.encode(fitted.json).count <= ThreadMessage.maxBytes)
    #expect(fitted.blocks.count == ThreadMessage.maxBlocks && fitted.blocks[0].fields["snapshot"] == nil)
    #expect(fitted.actions.count == 12)
}

@Test func theEnvelopeReadsBackAndKeepsWhatItDoesNotKnow() throws {
    var m = worst()
    m.rest = JSONObject(["later": .string("kept")])
    var o = m.json
    o["blocks"] = .array((o["blocks"]?.array ?? []) + [.object(JSONObject(["type": .string("x")]))])
    let back = try #require(ThreadMessage.read(o))
    #expect(back == m, "a block with no id is dropped; unknown keys stay")
    o["v"] = .int(ThreadMessage.version + 1)
    #expect(ThreadMessage.read(o) == nil, "a newer envelope is not rewritten")
}

@Test func threadAddSealsTheMessageAndChangeRewritesOnlyTheEnvelope() async throws {
    let (j, run) = try await World.journal()
    let m = ThreadMessage(role: .person, text: "had two coffees", blocks: [.init(type: "text", id: "b1", alt: "had two coffees", fields: JSONObject(["text": .string("had two coffees")]))])
    let text = String(decoding: JSON.encode(m.json), as: UTF8.self)
    let at = World.now.addingTimeInterval(-60)
    let r = try await run.run(ThreadAdd.self, .init(id: "M-1", at: at, message: text), ctx: World.ctx())
    applied(r)
    #expect(r.undo == nil && r.words.isEmpty)
    let stored = try #require(try await j.record(.coachThread, id: "M-1"))
    #expect(stored.ownerID == World.person && stored.createdAt.date == at)
    #expect(stored.opened.flatMap(ThreadMessage.read) == m)
    #expect(Set(stored.document.data.map(\.key)).isSubset(of: ["sealed", "ownerID", "createdAt"]))

    var changed = m
    changed.blocks.append(.init(type: "receipt", id: "b2", alt: "Undone: Logged 2 coffees."))
    let c = try await run.run(ThreadChange.self, .init(id: "M-1", message: String(decoding: JSON.encode(changed.json), as: UTF8.self)), ctx: World.ctx())
    applied(c)
    let after = try #require(try await j.record(.coachThread, id: "M-1"))
    #expect(after.opened.flatMap(ThreadMessage.read) == changed && after.createdAt == stored.createdAt)

    let bad = try await run.run(ThreadAdd.self, .init(id: "M-2", at: at, message: "{\"v\":1}"), ctx: World.ctx())
    #expect(bad.outcome == .refused([.shape]))
}
