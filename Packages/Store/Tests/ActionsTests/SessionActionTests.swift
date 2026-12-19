import Foundation
import Store
import Testing

@testable import Actions

/// The frozen app's sealed session log (known answer 13), saved by `session.end` and then answered.
private func storedLog() throws -> JSONObject {
    let url = ActionFixtures.directory.deletingLastPathComponent()
        .appendingPathComponent("known-answers/13-more-stored-documents.json")
    let cases = try #require(try JSON.decode(Data(contentsOf: url)).object?["cases"]?.array)
    let c = try #require(cases.first { $0.object?["name"]?.string == "trainingSessions-sealed" }?.object)
    return try #require(c["parsed"]?.object)
}

private func without(_ o: JSONObject, _ keys: Set<String>) -> [String: JSONValue] {
    Dictionary(uniqueKeysWithValues: o.entries.filter { !keys.contains($0.key) }.map { ($0.key, $0.value) })
}

@Test func endThenAnswersKeepEveryOtherField() async throws {
    let (j, run) = try await World.journal()
    let parsed = try storedLog()
    let content = String(decoding: JSON.encode(parsed), as: UTF8.self)
    let saved = try await run.run(SessionEnd.self, .init(id: "s-1", content: content), ctx: World.ctx())
    #expect(saved.outcome == .applied)
    let first = try #require(try await j.record(.trainingSessions, id: "s-1"))
    #expect(first.sessionLog?.json == parsed)
    #expect(first.createdAt.seconds == 1_793_655_600)

    let again = try await run.run(SessionEnd.self, .init(id: "s-1", content: content), ctx: World.ctx())
    #expect(again.outcome == .refused([.already]))

    let checked = try await run.run(SessionMorningCheck.self, .init(logID: "s-1", felt: .drained), ctx: World.ctx())
    #expect(checked.outcome == .applied)
    let fb = try await run.run(SessionFeedbackSave.self, .init(logID: "s-1", enjoy: 4), ctx: World.ctx())
    #expect(fb.outcome == .applied)
    let log = try #require(try await j.record(.trainingSessions, id: "s-1")?.sessionLog)
    #expect(log.feltNextDay == .drained && log.feltNextDayAtMs == Int64(World.now.timeIntervalSince1970 * 1000))
    #expect(log.feedback?.enjoy == 4)
    #expect(without(log.json, ["feltNextDay", "feltNextDayAt", "fb"]) == without(parsed, []))

    let gone = try await run.run(SessionMorningCheck.self, .init(logID: "nope", felt: .fine), ctx: World.ctx())
    #expect(gone.outcome == .refused([.gone]))
}

@Test func nothingToReportSavesFine() async throws {
    let (j, run) = try await World.journal()
    var parsed = try storedLog()
    parsed["feltAfter"] = nil
    parsed["effort"] = nil
    parsed["note"] = nil
    _ = try await run.run(
        SessionEnd.self, .init(id: "s-2", content: String(decoding: JSON.encode(parsed), as: UTF8.self)),
        ctx: World.ctx())
    _ = try await run.run(SessionFeedbackSave.self, .init(logID: "s-2"), ctx: World.ctx())
    #expect(try await j.record(.trainingSessions, id: "s-2")?.sessionLog?.feltAfter == .fine)
}
