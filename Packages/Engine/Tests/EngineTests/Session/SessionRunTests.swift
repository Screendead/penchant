import Foundation
import Store
import Testing
@testable import Engine

// Behaviour written from the frozen engine's source; not known answers. Vectors from
// test/train_session_engine_test.dart replace these when they exist.
@Suite struct SessionRunTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func plan() -> SessionPlan {
        var squat = Block(name: "Squat")
        squat.sets = 2
        squat.reps = "8–10"
        squat.restSeconds = 60
        var walk = Block(name: "Walk")
        walk.seconds = 300
        return SessionPlan(key: "k", kind: .strength, title: "S", minutes: 20, warmup: [walk],
                           groups: [BlockGroup(blocks: [squat])], cooldown: [])
    }

    @Test func stepsAndCountdownByWallClock() {
        var run = SessionRun(id: "a", ref: nil, plan: plan(), startedAt: t0)
        #expect(run.steps.map(\.kind) == [.timed, .set, .rest, .set])
        #expect(run.phase == .leadIn)
        run.tick(t0.addingTimeInterval(303))
        #expect(run.step == 1 && run.phase == .waiting)
        run.apply(.setDone(SetLog(step: 1, reps: 9)), at: t0.addingTimeInterval(340))
        #expect(run.phase == .running && run.steps[run.step].kind == .rest)
        run.apply(.pause, at: t0.addingTimeInterval(350))
        run.tick(t0.addingTimeInterval(1000))
        #expect(run.remaining(at: t0.addingTimeInterval(1000)) == 50)
        run.apply(.resume, at: t0.addingTimeInterval(1000))
        run.tick(t0.addingTimeInterval(1050))
        #expect(run.phase == .waiting)
        run.apply(.setDone(SetLog(step: 1, reps: 3)), at: t0.addingTimeInterval(1060))
        // A breach on the session's last set gets no panel, so it was not one.
        #expect(run.finished && run.breach == nil && run.breaches.isEmpty)
    }

    @Test func nextAndBackGoMoveByMoveInsideAWarmUp() {
        var warm = Block(name: "Warm-up")
        warm.seconds = 90
        warm.moves = [BlockMove(variant: "march", seconds: 30), BlockMove(variant: "hip_circles", seconds: 30), BlockMove(variant: "arm_circles", seconds: 30)]
        var walk = Block(name: "Walk")
        walk.seconds = 300
        let plan = SessionPlan(key: "k", kind: .strength, title: "S", minutes: 20, warmup: [warm], groups: [BlockGroup(blocks: [walk])], cooldown: [])
        var run = SessionRun(id: "a", ref: nil, plan: plan, startedAt: t0)
        let start = t0.addingTimeInterval(TimeInterval(SessionRun.leadInSeconds))
        run.pass(at: start.addingTimeInterval(10))
        run.apply(.next, at: start.addingTimeInterval(10))
        #expect(run.step == 0 && run.move(at: start.addingTimeInterval(10))?.index == 1)
        #expect(run.remaining(at: start.addingTimeInterval(10)) == 60)
        run.apply(.previous, at: start.addingTimeInterval(15))
        #expect(run.move(at: start.addingTimeInterval(15))?.index == 0 && run.remaining(at: start.addingTimeInterval(15)) == 90)
        run.apply(.next, at: start.addingTimeInterval(16))
        run.apply(.next, at: start.addingTimeInterval(17))
        #expect(run.step == 0 && run.move(at: start.addingTimeInterval(17))?.index == 2)
        run.apply(.next, at: start.addingTimeInterval(18))
        #expect(run.step == 1)
    }

    /// To the first set, and that set done with 30 reps where 8 to 10 were asked.
    private func broken(_ reach: CoachReach) -> SessionRun {
        var run = SessionRun(id: "a", ref: nil, plan: plan(), startedAt: t0)
        run.apply(.coach(reach), at: t0)
        run.pass(at: t0.addingTimeInterval(303))
        run.apply(.setDone(SetLog(step: 1, reps: 30)), at: t0.addingTimeInterval(340))
        return run
    }

    @Test func aNumberOutsideThePlanCanBeCorrectedBeforeAnyoneIsAsked() {
        var run = broken(.open)
        #expect(run.breach?.stage == .fixing && run.paused)
        run.apply(.act, at: t0.addingTimeInterval(343))
        #expect(run.breach == nil && run.fixing == 1 && !run.paused && run.breaches.isEmpty)
        run.apply(.fill(at: 1, SetLog(step: 1, reps: 10)), at: t0.addingTimeInterval(350))
        run.apply(.next, at: t0.addingTimeInterval(360))
        #expect(run.breach == nil && run.fixing == nil && run.sets.map(\.reps) == [10])

        // Left wrong, it is judged once more when the session moves on, with no second chance to correct it.
        var wrong = broken(.closed)
        wrong.apply(.act, at: t0.addingTimeInterval(343))
        wrong.apply(.next, at: t0.addingTimeInterval(360))
        #expect(wrong.breach?.stage == .verdict && wrong.breach?.noCoach == .unreachable)
        wrong.apply(.resume, at: t0.addingTimeInterval(361))
        #expect(wrong.paused)
        wrong.apply(.act, at: t0.addingTimeInterval(362))
        #expect(!wrong.paused && wrong.breaches.map(\.by) == [.device])
    }

    @Test func theCoachHoldsABrokenSetAndChangesWhatIsAhead() {
        var run = broken(.withoutHeart)
        run.pass(at: t0.addingTimeInterval(348))
        #expect(run.breach?.asking == true)
        var next = plan()
        next.groups[0].blocks[0].sets = 4
        run.apply(.revise(next), at: t0.addingTimeInterval(349))
        #expect(run.steps.filter { $0.kind == .set }.count == 4 && run.sets.count == 1)
        run.apply(.decide(.push, why: "Good.", restSeconds: nil, edited: true), at: t0.addingTimeInterval(350))
        #expect(run.breach?.stage == .verdict && run.paused && run.breaches.last?.by == .coach)
        run.apply(.act, at: t0.addingTimeInterval(360))
        #expect(run.breach == nil && !run.paused)
        // An exercise swapped takes its sets with it: they would read as the new one's.
        next.groups[0].blocks[0].variant = "push-up"
        run.apply(.revise(next), at: t0.addingTimeInterval(361))
        #expect(run.sets.isEmpty)
    }

    @Test func aCoachThatGoesAwayLeavesTheBreachToTheDevice() {
        var run = broken(.open)
        run.apply(.keepNumber, at: t0.addingTimeInterval(341))
        #expect(run.breach?.asking == true)
        run.apply(.coach(.closed), at: t0.addingTimeInterval(345))
        #expect(run.breach?.stage == .verdict && run.breaches.last?.by == .device)
    }

    @Test func aSetKeepsWhatWasDialledAndLeavesTheLogWhenStruck() {
        var kitted = plan()
        kitted.groups[0].blocks[0].load = .db
        kitted.groups[0].blocks[0].kg = 11
        var run = SessionRun(id: "a", ref: nil, plan: kitted, startedAt: t0, loads: [.db: [5, 10, 12.5]])
        run.pass(at: t0.addingTimeInterval(303))
        #expect(run.draft(1)?.kg == 10)
        run.apply(.fill(at: 1, SetLog(step: 1, reps: 9, kg: 12.5)), at: t0.addingTimeInterval(310))
        run.apply(.setDone(run.draft(1)!), at: t0.addingTimeInterval(320))
        run.apply(.strike(at: 1), at: t0.addingTimeInterval(325))
        #expect(run.sets.isEmpty && run.doneSets.first?.log.kg == 12.5)
        run.apply(.fill(at: 1, SetLog(step: 1, reps: 8, kg: 10)), at: t0.addingTimeInterval(326))
        #expect(run.sets == [SetLog(step: 1, reps: 8, kg: 10)])
    }

    @Test func defaultBoundsReps() {
        var b = Block(name: "Squat")
        b.reps = "8–10"
        b.kg = 20
        let bounds = Bounds.defaultBounds(b, .strength)
        #expect(bounds?.reps == BoundRange(low: 6, high: 12))
        #expect(bounds?.kg == BoundRange(low: 18, high: 22))
        #expect(Bounds.hrStopPct(nil, hrMeds: true) == nil)
        #expect(Bounds.bpmOfPct(105, 186) == 195)
    }

    func breathe() -> SessionPlan {
        var b = Block(name: "Breathe and stretch")
        b.seconds = 600
        return SessionPlan(key: "w1-mob", kind: .walk, title: "Breathe and stretch", minutes: 10,
                           groups: [BlockGroup(blocks: [b])])
    }

    @Test func aSessionSkippedAtOnceLeavesNoLog() {
        var run = SessionRun(id: "a", ref: nil, plan: breathe(), startedAt: t0)
        run.apply(.next, at: t0.addingTimeInterval(3))
        // As the frozen run does, a session moved to its end is done; under a minute with no set, nothing is saved.
        #expect(run.finished && run.outcome == .done && run.sets.isEmpty)
        #expect(!run.worthSaving(at: t0.addingTimeInterval(30)))
        #expect(run.log(outcome: run.outcome, at: t0.addingTimeInterval(30), zone: .gmt) == nil)

        var ended = SessionRun(id: "b", ref: nil, plan: breathe(), startedAt: t0)
        ended.apply(.end, at: t0.addingTimeInterval(20))
        #expect(ended.log(outcome: ended.outcome, at: t0.addingTimeInterval(20), zone: .gmt) == nil)

        var longer = SessionRun(id: "c", ref: nil, plan: breathe(), startedAt: t0)
        longer.apply(.next, at: t0.addingTimeInterval(90))
        #expect(longer.log(outcome: longer.outcome, at: t0.addingTimeInterval(90), zone: .gmt)?.outcome == .done)
    }

    @Test func aFinishedSessionKeepsItsNameAndMinutes() throws {
        var run = SessionRun(id: "a", ref: nil, plan: breathe(), startedAt: t0)
        run.tick(t0.addingTimeInterval(603))
        #expect(run.phase == .over)
        run.apply(.next, at: t0.addingTimeInterval(615))
        // Saved half an hour after the finish: the minutes are the session's, not the wait's.
        let log = try #require(run.log(outcome: run.outcome, at: t0.addingTimeInterval(2400), zone: .gmt))
        #expect(log.served?.spec.title == "Breathe and stretch")
        #expect(log.served?.minutes == 10)
        #expect(countedMinutes(log) == 10)
        let stored = try #require(SessionLog.read(id: log.id, log.json))
        #expect(stored.served?.spec.title == "Breathe and stretch")
        #expect(countedMinutes(stored) == 10)
        // One ended in its first half minute is not the whole plan done.
        var brief = log
        brief.startedAtMs = brief.loggedAtMs.map { $0 - 22_000 }
        #expect(countedMinutes(brief) == 1)
    }
}
