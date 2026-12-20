import Foundation
import Store
import Testing

@testable import Actions

// World.now is Friday 18 December 2026 in London, so the open week is the one from Monday the 14th.

@Test func aMarkerRunAgainWithItsIdRenamesItAndUndoPutsTheOldNameBack() async throws {
    let (j, run) = try await World.journal()
    var ctx = World.ctx()
    ctx.newID = { "m-1" }
    _ = try await run.run(MarkerAdd.self, .init(day: "2026-07-20", name: " New job "), ctx: ctx)
    #expect(try await j.record(.dateMarkers, id: "m-1")?.dateMarker?.name == "New job")
    let renamed = try await run.run(MarkerAdd.self, .init(day: "2026-07-21", name: "Started", habitId: "h-wine"), ctx: ctx)
    let marker = try #require(try await j.record(.dateMarkers, id: "m-1")?.dateMarker)
    #expect(marker.day == "2026-07-21" && marker.name == "Started" && marker.habitID == "h-wine")
    _ = try await run.undo(try #require(renamed.undo), ctx: World.ctx())
    #expect(try await j.record(.dateMarkers, id: "m-1")?.dateMarker == DateMarker(id: "m-1", day: DayKey(year: 2026, month: 7, day: 20)!, name: "New job"))
}

@Test func aRemovedMarkerComesBackWithUndo() async throws {
    let (j, run) = try await World.journal()
    let added = try await run.run(MarkerAdd.self, .init(day: "2026-07-20", name: "Moved"), ctx: World.ctx())
    let id = try #require(added.refs.first?.id)
    #expect(try await run.run(MarkerRemove.self, .init(markerId: id), ctx: World.ctx()).outcome == .needsConfirm)
    let removed = try await run.run(MarkerRemove.self, .init(markerId: id), ctx: World.ctx(), confirmed: true)
    #expect(removed.words == "Removed Moved.")
    #expect(try await j.record(.dateMarkers, id: id) == nil)
    _ = try await run.undo(try #require(removed.undo), ctx: World.ctx())
    #expect(try await j.record(.dateMarkers, id: id)?.dateMarker?.name == "Moved")
}

@Test func aSecondGuessReplacesTheHabitsAndKeepsTheOthers() async throws {
    let (j, run) = try await World.journal()
    _ = try await run.run(HabitCreate.self, .init(name: "Coffee"), ctx: World.ctx(), confirmed: true)
    let coffee = try #require(try await j.habits().first { $0.name == "Coffee" }?.id)
    _ = try await run.run(CallItGuess.self, .init(week: "2026-12-14", habitId: "h-wine", low: 8, high: 10), ctx: World.ctx())
    _ = try await run.run(CallItGuess.self, .init(week: "2026-12-14", habitId: coffee, low: 14, high: 18), ctx: World.ctx())
    var later = World.ctx()
    later.now = World.now.addingTimeInterval(86400)
    let again = try await run.run(CallItGuess.self, .init(week: "2026-12-14", habitId: "h-wine", low: 9, high: 12), ctx: later)
    let week = try #require(try await j.record(.calls, id: "uid-1_2026-12-14")?.weekCalls)
    #expect(week.week == "2026-12-14")
    let saturday = DayKey(year: 2026, month: 12, day: 19)!
    #expect(week.guesses.first { $0.habitID == "h-wine" } == CallGuess(habitID: "h-wine", low: 9, high: 12, madeOn: saturday))
    #expect(week.guesses.count == 2)
    _ = try await run.undo(try #require(again.undo), ctx: later)
    let back = try #require(try await j.record(.calls, id: "uid-1_2026-12-14")?.weekCalls)
    #expect(back.guesses.first { $0.habitID == "h-wine" }?.high == 10)
}

@Test func aGuessIsOpenOnlyInItsOwnWeek() async throws {
    let (_, run) = try await World.journal()
    let next = try await run.run(CallItGuess.self, .init(week: "2026-12-21", habitId: "h-wine", low: 1, high: 2), ctx: World.ctx())
    #expect(next.outcome == .refused([.closed]))
    var sunday = World.ctx()
    sunday.now = World.now.addingTimeInterval(2 * 86400 + 11 * 3600)
    let last = try await run.run(CallItGuess.self, .init(week: "2026-12-14", habitId: "h-wine", low: 1, high: 2), ctx: sunday)
    #expect(last.outcome == .applied)
}
