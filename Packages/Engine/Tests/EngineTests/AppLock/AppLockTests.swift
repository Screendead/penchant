import Foundation
import Testing

@testable import Engine

@Suite struct AppLockTests {
    let t0 = Date(timeIntervalSince1970: 1_797_000_000)

    @Test func offNeverCoversOrAsks() {
        var lock = AppLock(on: false)
        #expect(!lock.covered)
        #expect(lock.handle(.becameActive(at: t0, deviceCanAsk: true)) == .none)
        #expect(lock.handle(.becameInactive(at: t0)) == .none)
        #expect(!lock.covered)
    }

    @Test func launchIsCoveredAndAsksOnceThenWaitsForItsButton() {
        var lock = AppLock(on: true)
        #expect(lock.covered)
        #expect(lock.handle(.becameActive(at: t0, deviceCanAsk: true)) == .ask)
        // The sheet takes and returns the foreground.
        #expect(lock.handle(.becameInactive(at: t0)) == .none)
        #expect(lock.handle(.asked(passed: false)) == .none)
        #expect(lock.handle(.becameActive(at: t0, deviceCanAsk: true)) == .none)
        #expect(lock.covered)
        #expect(lock.handle(.unlockTapped) == .ask)
        #expect(lock.handle(.unlockTapped) == .none)
        #expect(lock.handle(.asked(passed: true)) == .none)
        #expect(lock.handle(.becameActive(at: t0, deviceCanAsk: true)) == .none)
        #expect(!lock.covered)
    }

    @Test func theSwitcherShowsTheCoverAndAMinuteAwayLocks() {
        var lock = AppLock(on: true)
        _ = lock.handle(.becameActive(at: t0, deviceCanAsk: true))
        _ = lock.handle(.asked(passed: true))
        #expect(lock.handle(.becameInactive(at: t0)) == .none)
        #expect(lock.covered)
        #expect(lock.handle(.becameActive(at: t0.addingTimeInterval(59), deviceCanAsk: true)) == .none)
        #expect(!lock.covered)
        _ = lock.handle(.becameInactive(at: t0.addingTimeInterval(100)))
        #expect(lock.handle(.becameActive(at: t0.addingTimeInterval(160), deviceCanAsk: true)) == .ask)
        #expect(lock.phase == .locked(asking: true))
    }

    @Test func theSystemsOwnSheetDoesNotStartTheClock() {
        var lock = AppLock(on: true)
        _ = lock.handle(.becameActive(at: t0, deviceCanAsk: true))
        _ = lock.handle(.becameInactive(at: t0))
        _ = lock.handle(.asked(passed: true))
        // Two minutes on the sheet, then back: still open.
        #expect(lock.handle(.becameActive(at: t0.addingTimeInterval(120), deviceCanAsk: true)) == .none)
        #expect(lock.phase == .open)
    }

    @Test func aRemovedPasscodeTurnsTheLockOffAndSaysSo() {
        var lock = AppLock(on: true)
        #expect(lock.handle(.becameActive(at: t0, deviceCanAsk: false)) == .turnedItselfOff)
        #expect(!lock.on)
        #expect(!lock.covered)
    }

    @Test func turningItOnOpensAndTurningItOffUncovers() {
        var lock = AppLock(on: false)
        _ = lock.handle(.switched(on: true))
        #expect(lock.phase == .open)
        _ = lock.handle(.becameInactive(at: t0))
        #expect(lock.covered)
        _ = lock.handle(.switched(on: false))
        #expect(!lock.covered)
    }
}
