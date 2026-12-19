import Foundation
import Store
import Testing

@testable import Actions

@Test func aCorrectedSetKeepsTheRestOfTheStoredLog() async throws {
    let (j, run) = try await World.journal()
    let logged = try await run.run(
        WorkoutLog.self, .init(kind: "strength", start: World.now.addingTimeInterval(-3600), minutes: 30, distanceM: 1200),
        ctx: World.ctx(), confirmed: true)
    let id = try #require(logged.refs.first?.id)
    for (set, reps) in [(0, 12), (1, 10)] {
        let r = try await run.run(SessionFixSet.self, .init(logId: id, step: 0, set: Int64(set), reps: Int64(reps), kg: 20), ctx: World.ctx())
        #expect(r.outcome == .applied)
    }
    let fixed = try await run.run(SessionFixSet.self, .init(logId: id, step: 0, set: 0, reps: 15, kg: 20), ctx: World.ctx())
    var stored = try #require(try await j.record(.trainingSessions, id: id))
    #expect(stored.sessionLog?.results == [SetLog(step: 0, reps: 15, kg: 20), SetLog(step: 0, reps: 10, kg: 20)])
    #expect(stored.opened?["distanceM"] == .double(1200))

    let out = try await run.run(SessionFixSet.self, .init(logId: id, step: 0, set: 0, notDone: true), ctx: World.ctx())
    stored = try #require(try await j.record(.trainingSessions, id: id))
    #expect(out.outcome == .applied && stored.sessionLog?.results == [SetLog(step: 0, reps: 10, kg: 20)])
    _ = try await run.undo(try #require(out.undo), ctx: World.ctx())
    _ = try await run.undo(try #require(fixed.undo), ctx: World.ctx())
    #expect(try await j.record(.trainingSessions, id: id)?.sessionLog?.results.first?.reps == 12)

    let tooMany = try await run.run(SessionFixSet.self, .init(logId: id, step: 0, set: 0, reps: 501), ctx: World.ctx())
    #expect(tooMany.outcome == .refused([.fits]))

    let deleted = try await run.run(SessionDeleteLog.self, .init(logId: id), ctx: World.ctx(), confirmed: true)
    #expect(try await j.record(.trainingSessions, id: id) == nil)
    _ = try await run.undo(try #require(deleted.undo), ctx: World.ctx())
    #expect(try await j.record(.trainingSessions, id: id)?.opened?["distanceM"] == .double(1200))
}
