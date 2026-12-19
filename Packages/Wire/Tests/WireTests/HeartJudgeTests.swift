import Testing
@testable import Wire

// Rules from the frozen BoundsWatch, written from its source; not known answers. Vectors from
// test/train_bounds_test.dart replace these when they exist.
@Suite struct HeartJudgeTests {
    @Test func stopNeedsThreeReadingsOverTwentySeconds() {
        var j = HeartJudge(bounds: HeartBounds(ceiling: 180))
        #expect(j.read(bpm: 181, atMs: 0) == nil)
        #expect(j.read(bpm: 182, atMs: 10_000) == nil)
        let fire = j.read(bpm: 183, atMs: 20_000)
        #expect(fire == HeartFire(verdict: .stop, mean: 182, outsideMs: 20_000))
        #expect(j.read(bpm: 183, atMs: 25_000) == nil)
    }

    @Test func stopRearmsTenUnder() {
        var j = HeartJudge(bounds: HeartBounds(ceiling: 180))
        for t in stride(from: Int64(0), through: 20_000, by: 5_000) { _ = j.read(bpm: 185, atMs: t) }
        #expect(!j.armed)
        _ = j.read(bpm: 175, atMs: 24_000)
        #expect(!j.armed)
        _ = j.read(bpm: 170, atMs: 28_000)
        #expect(j.armed)
        let late = j.otherStop(atMs: 28_000)
        #expect(!late)
    }

    @Test func nothingJudgedWhilePaused() {
        var j = HeartJudge(bounds: HeartBounds(ceiling: 180))
        for t in stride(from: Int64(0), through: 30_000, by: 5_000) {
            #expect(j.judge(bpm: 190, atMs: t, paused: true) == .within)
        }
    }

    @Test func rangeWaitsQuietThenWindow() {
        var j = HeartJudge(bounds: HeartBounds(low: 100, high: 140, window: 60))
        j.enter(j.bounds, atMs: 0)
        #expect(j.read(bpm: 150, atMs: 29_000) == nil)
        var fire: HeartFire?
        for t in stride(from: Int64(30_000), through: 90_000, by: 5_000) { fire = j.read(bpm: 150, atMs: t) ?? fire }
        #expect(fire?.verdict == .above)
    }

    @Test func recoveryHighHoldsTheRestInsteadOfBreaking() {
        var j = HeartJudge(bounds: HeartBounds(high: 130, window: 30, restGate: true))
        j.enter(j.bounds, atMs: 0)
        var fire: HeartFire?
        for t in stride(from: Int64(0), through: 120_000, by: 5_000) { fire = j.read(bpm: 150, atMs: t) ?? fire }
        #expect(fire == nil)
        #expect(j.restHeld)
    }

    @Test func sensorJumpDropped() {
        var j = HeartJudge(bounds: HeartBounds())
        _ = j.read(bpm: 100, atMs: 0)
        _ = j.read(bpm: 140, atMs: 2_000)
        #expect(j.lastBpm == 100)
        _ = j.read(bpm: 140, atMs: 8_000)
        #expect(j.lastBpm == 140)
    }
}
