import Foundation
import Store
import Testing
import Wire
@testable import Engine

/// What a session tells the wrist and offers a set to start from: wrong here is a set logged wrong or a Watch that
/// stops on a step in a pocket, and neither shows until a real workout.
@Suite struct SessionCueTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func plan() -> SessionPlan {
        var warm = Block(name: "Warm-up")
        warm.seconds = 120
        warm.moves = [BlockMove(variant: "march", seconds: 60), BlockMove(variant: "arm-circles", seconds: 60)]
        var squat = Block(name: "Goblet squat 3×12")
        squat.sets = 3
        squat.reps = "8–12"
        squat.restSeconds = 90
        squat.variant = "goblet-squat-db"
        squat.load = .db
        return SessionPlan(key: "k", kind: .strength, title: "Strength A", minutes: 30, warmup: [warm], groups: [BlockGroup(blocks: [squat])])
    }

    func run(last: [String: LastDone] = [:]) -> SessionRun {
        SessionRun(id: "a", ref: nil, plan: plan(), startedAt: t0, hrMax: 180, lastDone: last)
    }

    @Test func aSetStartsFromLastTimeHeldToThePlan() {
        var fresh = run()
        fresh.pass(at: t0 + 200)
        #expect(fresh.draft(fresh.step) == SetLog(step: 1, reps: 8))
        #expect(fresh.cue(at: t0 + 200)?.label == "8–12 reps")

        var again = run(last: ["goblet-squat-db": LastDone(reps: [15, 11], kg: 14)])
        again.pass(at: t0 + 200)
        #expect(again.draft(again.step) == SetLog(step: 1, reps: 12, kg: 14))
        #expect(again.cue(at: t0 + 200)?.label == "8–12 reps · 14 kg")
        again.apply(.setDone(SetLog(step: 1, reps: 10, kg: 16)), at: t0 + 230)
        again.pass(at: t0 + 330)
        // This session's own last set, not last time's.
        #expect(again.draft(again.step) == SetLog(step: 1, reps: 10, kg: 16))
    }

    /// "Drop to 14 kg": the next set comes up as the coach asked for it, not as a copy of the one that was too heavy.
    @Test func aSetTheCoachChangedIsOfferedAsAskedFor() throws {
        var heavy = plan()
        heavy.groups[0].blocks[0].kg = 20
        var run = SessionRun(id: "a", ref: nil, plan: heavy, startedAt: t0, hrMax: 180)
        run.apply(.coach(.open), at: t0)
        run.pass(at: t0 + 200)
        run.apply(.setDone(SetLog(step: 1, reps: 4, kg: 20)), at: t0 + 230)
        run.apply(.keepNumber, at: t0 + 231)
        #expect(run.breach?.asking == true)
        heavy.groups[0].blocks[0].kg = 14
        run.apply(.revise(heavy), at: t0 + 233)
        run.apply(.decide(.ease, why: "Lighter.", restSeconds: nil, edited: true), at: t0 + 233)
        run.apply(.act, at: t0 + 233)
        run.apply(.next, at: t0 + 240)
        #expect(run.draft(run.step) == SetLog(step: 1, reps: 8, kg: 14))
        run.apply(.setDone(SetLog(step: 1, reps: 10, kg: 14)), at: t0 + 270)
        #expect(run.breach == nil)
        run.apply(.next, at: t0 + 280)
        #expect(run.draft(run.step) == SetLog(step: 1, reps: 10, kg: 14))

        run.apply(.end, at: t0 + 300)
        let log = try #require(run.log(outcome: .partial, at: t0 + 300, zone: .gmt))
        let last = try #require([log].lastDone["goblet-squat-db"])
        #expect(last == LastDone(reps: [4, 10], loads: [20, 14]) && last.kg == 14)
        var again = self.run(last: ["goblet-squat-db": last])
        again.pass(at: t0 + 200)
        #expect(again.lastTime == "4 at 20 kg, then 10 at 14 kg")
        #expect(SessionWords.sets([("12", 14), ("12", 14), ("12", 14)], pounds: false) == "3 × 12 at 14 kg")
        #expect(SessionWords.sets([("12", nil), ("9", nil)], pounds: false) == "12, 9")
    }

    @Test func theWatchCanFollowTheClockAlone() throws {
        let started = run()
        let cue = try #require(started.cue(at: t0))
        #expect(cue.title == "March on the spot" && cue.ends == (t0 + 63).timeIntervalSince1970)
        let ahead = try #require(cue.ahead)
        #expect(ahead.map(\.title) == ["Arm circles", "Goblet squat"])
        #expect(ahead[0].secs == 60 && ahead[0].lead == nil && ahead[1].secs == nil && ahead[1].set == 1)

        var resting = run()
        resting.pass(at: t0 + 200)
        resting.apply(.setDone(SetLog(step: 1, reps: 10)), at: t0 + 230)
        let rest = try #require(resting.cue(at: t0 + 230))
        #expect(rest.title == "Rest" && rest.label == "Goblet squat, set 2 of 3")
        #expect(rest.ahead?.map(\.title) == ["Goblet squat"])
    }

    /// The two apps read the clock a moment apart; the same step must not be sent again for it.
    @Test func theSameStepIsNotSentTwice() throws {
        var going = run()
        going.pass(at: t0 + 10)
        let first = try #require(going.cue(at: t0 + 10))
        going.pass(at: t0 + 11.2)
        #expect(try #require(going.cue(at: t0 + 11.2)).shows(sameAs: first))
        going.pass(at: t0 + 70)
        #expect(try #require(going.cue(at: t0 + 70)).shows(sameAs: first) == false)
    }

    @Test func theHeartOfASessionIsItsMinutes() throws {
        var tally = HeartTally()
        for i in 0..<36 { tally.take(i < 12 ? 120 : 150, at: t0 + Double(i) * 5, startedAt: t0, low: 130, high: 160) }
        let heart = try #require(tally.summary)
        #expect(heart.minutes == 3 && heart.avgBpm == 140 && heart.maxBpm == 150)
        #expect(heart.below == 1 && heart.within == 2 && heart.above == 0)
        tally.ended(avg: 138, peak: 171)
        #expect(tally.summary?.avgBpm == 138 && tally.summary?.maxBpm == 171)
        #expect(tally.reading(at: t0 + 180) == 150 && tally.reading(at: t0 + 400) == nil)
    }

    /// The wrist is told to wait while a recovery would be held for the heart, and not once it has come down.
    @Test func aHeldRecoveryIsHeldOnTheWristToo() throws {
        var hard = Block(name: "Hard")
        hard.seconds = 30
        var easy = Block(name: "Easy")
        easy.seconds = 60
        let plan = SessionPlan(key: "i", kind: .intervals, title: "Intervals", minutes: 4, groups: [BlockGroup(blocks: [hard, easy], iterations: 2)])
        var run = SessionRun(id: "a", ref: nil, plan: plan, startedAt: t0, hrMax: 180)
        run.apply(.heart(bpm: 160), at: t0 + 50)
        #expect(run.current?.boundsKind == .recovery)
        #expect(run.cue(at: t0 + 50)?.hold == 60)
        run.apply(.heart(bpm: 160), at: t0 + 97)
        #expect(run.current?.boundsKind == .recovery, "past its end, the phone is still on it")
        run.apply(.heart(bpm: 110), at: t0 + 110)
        #expect(run.current?.boundsKind != .recovery && run.cue(at: t0 + 110)?.hold == nil)
    }

    /// The coach's own ceiling on a step holds, on a heart-rate medicine too, where the defaults ask nothing.
    @Test func aStepIsHeldToTheCoachsOwnLimits() throws {
        func breach(_ bounds: Store.StepBounds?, bpm: Int, hrMeds: Bool = false) -> BreachKind? {
            let step = StepSpec(variant: "walk", seconds: 1200, bounds: bounds)
            let plan = planFromSnapshot(
                SessionSnapshot(key: "c", spec: SessionSpec(kind: .easy, title: "Walk", groups: [GroupSpec(steps: [step])]), minutes: 20))
            // As a session's device file keeps it.
            let kept = planFromSnapshot(SessionSnapshot.read(.object(snapshotOf(plan)!.json))!)
            var run = SessionRun(id: "a", ref: nil, plan: kept, startedAt: t0, hrMax: 180, hrMeds: hrMeds)
            for i in stride(from: 5, through: 600, by: 5) where run.breaches.isEmpty { run.apply(.heart(bpm: bpm), at: t0 + Double(i)) }
            return run.breaches.first?.kind
        }
        let low = Store.StepBounds(hr: BoundsRange(high: 55))
        // 110 of 180 is 61 %: inside an easy step's own 57 to 70.
        #expect(breach(low, bpm: 110) == .hrHigh)
        #expect(breach(low, bpm: 110, hrMeds: true) == .hrHigh)
        #expect(breach(nil, bpm: 110) == nil)
        #expect(breach(nil, bpm: 135) == .hrHigh)
    }

    /// Over the stop ceiling nobody carries straight on, whatever the coach says.
    @Test func aStopIsNeverWavedThrough() {
        var run = run()
        run.apply(.coach(.open), at: t0)
        run.pass(at: t0 + 30)
        run.apply(.watchStop(bpm: 178), at: t0 + 40)
        #expect(run.breach?.asking == true)
        run.apply(.decide(.carryOn, why: "Fine.", restSeconds: nil, edited: false), at: t0 + 45)
        #expect(run.breach?.verdict == .cooldown && run.breaches.first?.verdict == .cooldown)
        run.apply(.act, at: t0 + 50)
        #expect(run.breach == nil && (run.finished || run.current?.place == .cooldown))
    }
}
