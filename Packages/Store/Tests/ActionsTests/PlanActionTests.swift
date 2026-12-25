import Foundation
import Store
import Testing

@testable import Actions

// Today is Friday 2026-12-18. The table serves strength on Saturday and a walk on Monday.

private func strength(kg: Double? = 16) -> SessionSpec {
    SessionSpec(
        kind: .strength, title: "Strength A",
        warmup: [StepSpec(variant: "walk", seconds: 300)],
        groups: [
            GroupSpec(
                steps: [
                    StepSpec(
                        variant: "goblet-squat", sets: 3, reps: "8–12", restSec: 90, kg: kg,
                        bounds: StepBounds(kg: BoundsRange(low: 12, high: 20))),
                    StepSpec(variant: "push-up", sets: 3, reps: "8–12", restSec: 60),
                ], rounds: 1)
        ])
}

private let walk = SessionSpec(
    kind: .walk, title: "Walk", groups: [GroupSpec(steps: [StepSpec(variant: "walk", seconds: 1800)])])

private func planned(_ ref: String, _ spec: SessionSpec, key: String) -> CoachState.PlannedSession {
    .new(ref: SessionRef.parse(.string(ref))!, snapshot: SessionSnapshot(key: key, spec: spec, minutes: 30))
}

private let table: [String: [CoachState.PlannedSession]] = [
    "2026-12-19": [planned("2026-12-19/1", strength(), key: "n-w03-str-a")],
    "2026-12-21": [planned("2026-12-21/1", walk, key: "n-w03-walk")],
]

private let menu: [String: PlanMenuItem] = [
    "walk": PlanMenuItem(name: "Walk", variantClass: "walk", strength: false),
    "goblet-squat": PlanMenuItem(name: "Goblet squat", variantClass: "squat", strength: true),
    "split-squat": PlanMenuItem(name: "Split squat", variantClass: "squat", strength: true),
    "push-up": PlanMenuItem(name: "Push-up", variantClass: "push", strength: true),
]

private func ctx(running: String? = nil, logged: Set<String> = []) -> ActionContext {
    var c = World.ctx()
    c.tableSessions = { table[$0.text] ?? [] }
    c.planMenu = { menu[$0] }
    c.kitMakes = { _, kg in [8, 12, 16, 20, 24].contains(kg) }
    c.missCost = .full
    c.runningRef = { running }
    c.loggedRefs = { logged }
    return c
}

private func run<A: Action>(_ a: A.Type, _ i: A.Input, _ j: FoodJournal, _ c: ActionContext = ctx(), confirmed: Bool = true)
    async throws -> (ActionReceipt, ActionRunner)
{
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    return (try await runner.run(a, i, ctx: c, confirmed: confirmed), runner)
}

private func state(_ j: FoodJournal) async throws -> CoachState { try #require(try await j.coachState()).state }

@Test func movingATableSessionCopiesItsWeekAndUndoPutsItBack() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (r, runner) = try await run(SessionMove.self, .init(session: "2026-12-19/1", to: "2026-12-20"), j)
    #expect(r.outcome == .applied)
    #expect(r.words == "Moved Strength A to Sunday.")
    let s = try await state(j)
    #expect(s.weeks.map(\.weekStart) == ["2026-12-14"])
    #expect(s.weeks[0].sessions.map { "\($0.ref)" } == ["2026-12-20/1"])
    #expect(s.moves.map { "\($0.from)>\($0.to)" } == ["2026-12-19/1>2026-12-20/1"])
    let undo = try #require(r.undo)
    #expect(undo.expires == Schema.date("2026-12-19T00:00:00Z"), "Undo runs out at midnight")
    #expect(try await runner.undo(undo, ctx: ctx()).outcome == .applied)
    let back = try await state(j)
    #expect(back.weeks.isEmpty && back.moves.isEmpty)
}

@Test func moveRefusesAThirdSessionOnADay() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    _ = try await run(SessionAdd.self, .init(day: "2026-12-21", activity: "run", minutes: 30), j)
    let (r, _) = try await run(SessionMove.self, .init(session: "2026-12-19/1", to: "2026-12-21"), j)
    #expect(r.outcome == .refused([.perDay]))
}

@Test func skippingOwedClosesItIntoTheLedger() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (r, _) = try await run(SessionSkip.self, .init(session: "2026-12-19/1", owed: true, why: "Away"), j)
    #expect(r.words == "Skipped Strength A tomorrow. You owe it.")
    let s = try await state(j)
    let entry = try #require(s.ledger.first)
    #expect("\(entry.ref)" == "2026-12-19/1" && entry.skip == .owed && entry.skipWhy == "Away")
    #expect(entry.snapshot?.spec.title == "Strength A")
    #expect(s.weeks[0].sessions.allSatisfy { $0.ref.day != "2026-12-19" })
}

@Test func aWeekKeepsTodaysLoggedSessionAndReplacesTheRest() async throws {
    let monday = #"{"weekStart":"2026-12-14","sessions":[{"ref":"2026-12-15/1","snapshot":{"key":"a","minutes":30,"spec":{"kind":"walk","title":"Old walk","groups":[{"steps":[{"variant":"walk","seconds":1800}]}]}}},{"ref":"2026-12-18/1","snapshot":{"key":"b","minutes":30,"spec":{"kind":"walk","title":"Done walk","groups":[{"steps":[{"variant":"walk","seconds":1800}]}]}}},{"ref":"2026-12-19/1","snapshot":{"key":"c","minutes":30,"spec":{"kind":"walk","title":"Gone walk","groups":[{"steps":[{"variant":"walk","seconds":1800}]}]}}}],"setAt":1}"#
    let j = FoodJournal(state: #"{"v":6,"rev":3,"weeks":["# + monday + "]}")
    let input = PlanSetWeek.Input(
        weekStart: "2026-12-14",
        sessions: [.init(day: "2026-12-20", session: PlanJSON(.object(walk.json)))], why: "Rest up.")
    let (r, _) = try await run(PlanSetWeek.self, input, j, ctx(logged: ["2026-12-18/1"]))
    #expect(r.outcome == .applied)
    let titles = try await state(j).weeks[0].sessions.map { "\($0.ref) \($0.snapshot.spec.title)" }
    #expect(titles == ["2026-12-15/1 Old walk", "2026-12-18/1 Done walk", "2026-12-20/1 Walk"])
}

/// Away on Monday and Saturday, then next week is written: Monday is planned again and owes nothing, and Saturday, in
/// this week, still does. Undo brings the skip back.
@Test func aWeekWrittenAgainOwesNothingForADaySkippedAhead() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    for ref in ["2026-12-19/1", "2026-12-21/1"] {
        _ = try await run(SessionSkip.self, .init(session: ref, owed: true, why: "Away"), j)
    }
    let input = PlanSetWeek.Input(
        weekStart: "2026-12-21", sessions: [.init(day: "2026-12-21", session: PlanJSON(.object(walk.json)))], why: "Home after all.")
    let (r, runner) = try await run(PlanSetWeek.self, input, j)
    #expect(try await state(j).ledger.map { "\($0.ref)" } == ["2026-12-19/1"])
    let token = try #require(r.undo)
    let kept = try #require(UndoToken(json: token.json))
    _ = try await runner.undo(kept, ctx: ctx())
    #expect(try await state(j).ledger.map { "\($0.ref) \($0.skip!)" } == ["2026-12-19/1 owed", "2026-12-21/1 owed"])
}

@Test func aWeekWaitsForAConfirm() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let input = PlanSetWeek.Input(
        weekStart: "2026-12-21", sessions: [.init(day: "2026-12-22", session: PlanJSON(.object(walk.json)))], why: "Easy.")
    let (r, _) = try await run(PlanSetWeek.self, input, j, confirmed: false)
    #expect(r.outcome == .needsConfirm)
    #expect(await j.writes == 0)
}

@Test func doTodayPutsALaterSessionOnTodayUnlessOneIsRunning() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (busy, _) = try await run(SessionDoToday.self, .init(session: "2026-12-21/1"), j, ctx(running: "2026-12-18/9"))
    #expect(busy.outcome == .refused([.running]))
    let (r, _) = try await run(SessionDoToday.self, .init(session: "2026-12-21/1"), j)
    #expect(r.words == "Walk is on today.")
    let s = try await state(j)
    #expect(s.weeks.flatMap(\.sessions).map { "\($0.ref)" }.contains("2026-12-18/1"))
    #expect(!s.weeks.flatMap(\.sessions).map { "\($0.ref)" }.contains("2026-12-21/1"))
}

@Test func swapKeepsTheDosesAndDropsTheOldLoadLimit() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (wrong, _) = try await run(SessionSwapExercise.self, .init(session: "2026-12-19/1", from: "goblet-squat", to: "walk"), j)
    #expect(wrong.outcome == .refused([.kind]))
    let (r, _) = try await run(SessionSwapExercise.self, .init(session: "2026-12-19/1", from: "goblet-squat", to: "split-squat"), j)
    #expect(r.words == "Swapped Goblet squat for Split squat in Strength A.")
    let step = try await state(j).weeks[0].sessions[0].snapshot.spec.groups[0].steps[0]
    #expect(step.variant == "split-squat" && step.name == "Split squat" && step.sets == 3 && step.reps == "8–12")
    #expect(step.kg == nil && step.bounds == nil)
}

@Test func adjustDoseChangesOneStepAndHoldsItsLoadToTheKit() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (heavy, _) = try await run(SessionAdjustDose.self, .init(session: "2026-12-19/1", step: 1, kg: 18), j)
    #expect(heavy.outcome == .refused([.load]))
    let (warm, _) = try await run(SessionAdjustDose.self, .init(session: "2026-12-19/1", step: 0, rounds: 2), j)
    #expect(warm.outcome == .refused([.rounds]))
    let (r, _) = try await run(SessionAdjustDose.self, .init(session: "2026-12-19/1", step: 1, sets: 4, kg: 20, rounds: 2), j)
    #expect(r.outcome == .applied)
    let spec = try await state(j).weeks[0].sessions[0].snapshot.spec
    #expect(spec.groups[0].rounds == 2)
    #expect(spec.groups[0].steps[0].sets == 4 && spec.groups[0].steps[0].kg == 20)
    #expect(spec.groups[0].steps[1].sets == 3, "only the named step changes")
}

@Test func aRetestIsRecordedOnceAndUndoTakesOnlyIt() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let block = PlanSetBlock.Input(
        start: "2026-12-14", weeks: 8, goal: "Run 5 km",
        phases: [.init(weeks: 8, name: "Base", focus: "Easy")],
        retests: [.init(day: "2026-12-18", title: "5 km", measure: "minutes")], why: "A goal.")
    #expect(try await run(PlanSetBlock.self, block, j).0.outcome == .applied)
    let (r, runner) = try await run(PlanRecordRetest.self, .init(retest: "t1", day: "2026-12-18", value: 31.5), j)
    #expect(r.words == "Recorded: 5 km, 31.5 min.")
    #expect(try await run(PlanRecordRetest.self, .init(retest: "t1", day: "2026-12-18", value: 30), j).0.outcome
        == .refused([.alreadyGiven]))
    _ = try await runner.undo(try #require(r.undo), ctx: ctx())
    let s = try await state(j)
    #expect(s.retestResults.isEmpty && s.block?.retests.map(\.id) == ["t1"])
}

@Test func undoIsRefusedOnceThatWeekChangedAgain() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (moved, runner) = try await run(SessionMove.self, .init(session: "2026-12-19/1", to: "2026-12-20"), j)
    _ = try await runner.run(SessionAdd.self, .init(day: "2026-12-19", activity: "walk", minutes: 20), ctx: ctx())
    #expect(try await runner.undo(try #require(moved.undo), ctx: ctx()).outcome == .refused([.changed]))
}

@Test func undoOfAPlanChangeOutlastsAFoodChangeMadeSince() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (moved, runner) = try await run(SessionMove.self, .init(session: "2026-12-19/1", to: "2026-12-20"), j)
    let figures = FoodFigures(unit: "g", basis: 100, nutrients: ["kcal": 360])
    #expect(try await runner.run(FoodSave.self, .init(name: "Oats", figures: figures), ctx: ctx(), confirmed: true)
        .outcome == .applied)
    #expect(try await runner.undo(try #require(moved.undo), ctx: ctx()).outcome == .applied)
    let s = try await state(j)
    #expect(s.weeks.isEmpty && s.moves.isEmpty && s.foods.map(\.name) == ["Oats"])
}

@Test func anotherDeviceWritingFirstIsDecidedAgain() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    await j.beatOnce(#"{"v":6,"rev":3,"runsPlan":true}"#)
    let (r, _) = try await run(SessionAdd.self, .init(day: "2026-12-19", activity: "walk", minutes: 20), j)
    #expect(r.outcome == .applied)
    let s = try await state(j)
    #expect(s.runsPlan, "the other device's write is kept")
    #expect(s.weeks[0].sessions.map { "\($0.ref)" } == ["2026-12-19/1", "2026-12-19/2"])
}

final class Saved: @unchecked Sendable {
    let lock = NSLock()
    var bytes: Data?
    func put(_ d: Data) { lock.withLock { bytes = d } }
}

@Test func todaysPlanUndoOutlivesTheRunnerAndEndsAtMidnight() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let saved = Saved()
    let first = ActionRunner(journal: j, sealer: World.sealer)
    first.shelf.keepTokens(nil, now: World.now) { saved.put($0) }
    let moved = try await first.run(SessionMove.self, .init(session: "2026-12-19/1", to: "2026-12-20"), ctx: ctx())
    _ = try await first.run(FoodSave.self, .init(name: "Oats", figures: FoodFigures(unit: "g", basis: 100, nutrients: [:])),
        ctx: ctx(), confirmed: true)

    let late = ActionRunner(journal: j, sealer: World.sealer)
    late.shelf.keepTokens(saved.bytes, now: try #require(Schema.date("2026-12-19T00:00:01Z"))) { _ in }
    #expect(late.shelf.planTokens(now: World.now).isEmpty, "gone after midnight")

    let next = ActionRunner(journal: j, sealer: World.sealer)
    next.shelf.keepTokens(saved.bytes, now: World.now) { saved.put($0) }
    let held = try #require(next.shelf.planTokens(now: World.now).first)
    #expect(next.shelf.planTokens(now: World.now).count == 1, "only plan changes are kept")
    #expect(held == moved.undo)
    #expect(held.stillAsLeft(try await state(j)))
    #expect(try await next.undo(held, ctx: ctx()).outcome == .applied)
    let back = try await state(j)
    #expect(back.weeks.isEmpty && back.moves.isEmpty)
    let after = ActionRunner(journal: j, sealer: World.sealer)
    after.shelf.keepTokens(saved.bytes, now: World.now) { _ in }
    #expect(after.shelf.planTokens(now: World.now).isEmpty, "an undone change leaves the list")
}

@Test func aStrengthExerciseIsAddedAtTheProgrammesDose() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    var c = ctx()
    c.strengthSession = { id in
        id != "push-up"
            ? nil
            : SessionSpec(
                kind: .strength, title: "Push-up", warmup: [StepSpec(variant: "walk", seconds: 300)],
                groups: [GroupSpec(steps: [StepSpec(variant: "push-up", sets: 2, reps: "8–15", restSec: 120)])])
    }
    let (r, _) = try await run(SessionAdd.self, .init(day: "2026-12-21", activity: "push-up"), j, c)
    #expect(r.outcome == .applied)
    #expect(r.words == "Added: Push-up, 10 min, Monday.")
    let added = try #require(try await state(j).weeks.flatMap(\.sessions).first { $0.snapshot.spec.title == "Push-up" })
    #expect(added.snapshot.spec.kind == .strength)
    #expect(added.snapshot.spec.groups.flatMap(\.steps).map(\.sets) == [2])
    let (off, _) = try await run(SessionAdd.self, .init(day: "2026-12-21", activity: "goblet-squat"), j, c)
    #expect(off.outcome == .refused([.offMenu]), "the kit can't do it")
}

@Test func anEarlierChangeUndoesAgainOnceTheLaterOneIsUndone() async throws {
    let j = FoodJournal(state: #"{"v":6,"rev":3}"#)
    let (moved, runner) = try await run(SessionMove.self, .init(session: "2026-12-19/1", to: "2026-12-20"), j)
    let added = try await runner.run(SessionAdd.self, .init(day: "2026-12-19", activity: "walk", minutes: 20), ctx: ctx())
    let move = try #require(moved.undo)
    #expect(!move.stillAsLeft(try await state(j)))
    #expect(try await runner.undo(try #require(added.undo), ctx: ctx()).outcome == .applied)
    #expect(move.stillAsLeft(try await state(j)))
}
