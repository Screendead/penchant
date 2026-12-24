import Foundation
import Store
import Testing

@testable import Actions

@Test func intakeAnswersGoToTheAppStateAndNeverTheCoachState() async throws {
    let (j, run) = try await World.journal()
    #expect(try await run.run(IntakeAnswerSave.self, .init(id: "body.height", number: 180), ctx: World.ctx(), confirmed: true).outcome == .applied)
    #expect(try await run.run(IntakeAnswerSave.self, .init(id: "body.height", number: 181), ctx: World.ctx(), confirmed: true).outcome == .applied)
    #expect(try await run.run(IntakeMarkStale.self, .init(ids: ["goals.look"]), ctx: World.ctx(), confirmed: true).outcome == .applied)
    let copy = try #require(try await j.appState())
    #expect(copy.rev == 3)
    let intake = copy.state.intake
    #expect(intake.answers.first { $0.id == "body.height" }?.answer.number == .int(181))
    #expect(intake.history.first { $0.id == "body.height" }?.answers.first?.number == .int(180))
    #expect(intake.stale.map(\.id) == ["goals.look"])
    #expect(copy.state.areas == nil, "an answer is not a choice of areas")
    #expect(await j.docs[.coachState] == nil)
}

@Test func undoPutsTheEarlierAnswerBackUnlessItWasAnsweredAgain() async throws {
    let (j, run) = try await World.journal()
    let answered = { (text: String) in
        try await run.run(IntakeAnswerSave.self, .init(id: "health.injuries", text: text), ctx: World.ctx(), confirmed: true)
    }
    let kept = { try await j.appState()?.state.intake.answers.first { $0.id == "health.injuries" }?.answer.text }
    let first = try await answered("Knee")
    let second = try await answered("Knee and shoulder")
    #expect(try await run.undo(try #require(first.undo), ctx: World.ctx()).outcome == .refused([.changed]))
    #expect(try await run.undo(try #require(second.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await kept() == "Knee")
    #expect(try await j.appState()?.state.intake.history.isEmpty == true, "the answer put back is not also in its history")
    #expect(try await run.undo(try #require(first.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await kept() == nil)
}

@Test func choosingFoodRecordsTheChoiceAndUndoPutsItBack() async throws {
    let (j, run) = try await World.journal()
    let off = try await run.run(AreasSet.self, .init(area: .food, on: false), ctx: World.ctx())
    #expect(off.outcome == .applied && off.words == "Food is out of the bar.")
    #expect(try await j.appState()?.state.areas == [], "chosen none is kept apart from never chosen")
    let on = try await run.run(AreasSet.self, .init(area: .food, on: true), ctx: World.ctx())
    #expect(try await j.appState()?.state.areas == ["food"])
    #expect(try await run.undo(try #require(on.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await j.appState()?.state.areas == [])
    #expect(try await run.undo(try #require(off.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await j.appState()?.state.areas == nil, "undoing the first choice leaves the person never having chosen")
}

@Test func aScreenDayKeepsEachStepOnceAtItsFirstTime() async throws {
    let (j, run) = try await World.journal()
    let first = ScreenDayKeep.Input(day: "2026-12-18", steps: [.init(step: 30, at: 2000), .init(step: 15, at: 1000)])
    #expect(try await run.run(ScreenDayKeep.self, first, ctx: World.ctx(), confirmed: true).outcome == .applied)
    let again = ScreenDayKeep.Input(day: "2026-12-18", steps: [.init(step: 30, at: 1500), .init(step: 60, at: 3000)])
    #expect(try await run.run(ScreenDayKeep.self, again, ctx: World.ctx(), confirmed: true).outcome == .applied)
    #expect(try await run.run(ScreenDayKeep.self, again, ctx: World.ctx(), confirmed: true).outcome == .applied)
    let record = try #require(try await j.record(.screenDays, id: "uid-1_2026-12-18"))
    #expect(ScreenDayKeep.steps(record.opened) == [.init(step: 15, at: 1000), .init(step: 30, at: 1500), .init(step: 60, at: 3000)])
    #expect(record.createdAt.seconds == 1)
    #expect(await j.written.filter { $0.0.collection == .screenDays }.map(\.0.op) == [.create, .update])
}

@Test func theFirstChoiceIsWrittenOnlyForAPersonWhoNeverChose() async throws {
    let (j, run) = try await World.journal()
    _ = try await run.run(AreasSet.self, .init(area: .food, on: true), ctx: World.ctx())
    #expect(try await run.run(AreasFirstChoice.self, .init(food: false), ctx: World.ctx(), confirmed: true).outcome == .applied)
    #expect(try await j.appState()?.state.areas == ["food"], "a choice already made stays")
    #expect(try await j.appState()?.rev == 1)

    let (fresh, again) = try await World.journal()
    _ = try await again.run(AreasFirstChoice.self, .init(food: false), ctx: World.ctx(), confirmed: true)
    #expect(try await fresh.appState()?.state.areas == [])
}
