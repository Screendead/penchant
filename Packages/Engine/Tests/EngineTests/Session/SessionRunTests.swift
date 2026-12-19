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
}
