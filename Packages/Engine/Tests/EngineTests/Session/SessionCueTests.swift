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

    /// The stop ceiling goes to a wrist that judges beats, not the percentage a session stores.
    @Test func aPersonsAnswerStandsOverTheCeiling() {
        var hot = run()
        hot.pass(at: t0 + 30)
        hot.apply(.watchStop(bpm: 178), at: t0 + 40)
        #expect(hot.breach == nil || hot.breach?.askUntil == nil)
        var asked = run()
        asked.coachReachable = true
        asked.pass(at: t0 + 30)
        asked.apply(.watchStop(bpm: 178), at: t0 + 40)
        #expect(asked.breach?.askUntil != nil)
        asked.apply(.answer(.carryOn), at: t0 + 45)
        #expect(asked.breach == nil && !asked.finished && !asked.paused && asked.step == 0)
    }
}
