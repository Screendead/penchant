import Engine
import Foundation
import Observation
import Store
import SwiftUI

/// Where App lock's switch is kept: this phone, not the account, so it is read at launch before anyone is signed
/// in and before the first frame. It is not a `SettingKey`: the coach cannot change it and the guide lists the
/// page, not a key.
protocol AppLockStoring: Sendable {
    var on: Bool { get }
    func set(on: Bool)
    /// The lock turned itself off because the passcode went; cleared when the line saying so is dismissed.
    var turnedItselfOff: Bool { get }
    func set(turnedItselfOff: Bool)
}

struct DefaultsAppLockStore: AppLockStoring, @unchecked Sendable {
    let defaults: UserDefaults
    static let onKey = "appLock.on"
    static let turnedOffKey = "appLock.turnedItselfOff"
    var on: Bool { defaults.bool(forKey: Self.onKey) }
    func set(on: Bool) { defaults.set(on, forKey: Self.onKey) }
    var turnedItselfOff: Bool { defaults.bool(forKey: Self.turnedOffKey) }
    func set(turnedItselfOff: Bool) { defaults.set(turnedItselfOff, forKey: Self.turnedOffKey) }
}

final class MemoryAppLockStore: AppLockStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var isOn: Bool
    private var turnedOff = false
    init(on: Bool = false) { isOn = on }
    var on: Bool { lock.withLock { isOn } }
    func set(on: Bool) { lock.withLock { isOn = on } }
    var turnedItselfOff: Bool { lock.withLock { turnedOff } }
    func set(turnedItselfOff: Bool) { lock.withLock { turnedOff = turnedItselfOff } }
}

/// App lock for the window: `Engine.AppLock` fed by the scene, the device check and the switch. Made with the
/// session, before the first frame.
@MainActor @Observable final class AppLockModel {
    private(set) var lock: AppLock
    /// Set when the lock turned itself off; Today's strip says so once (`AppLockWords.turnedItselfOff`).
    private(set) var turnedItselfOff: Bool

    @ObservationIgnored private let store: any AppLockStoring
    @ObservationIgnored private let auth: any DeviceOwnerAuthing
    @ObservationIgnored private let clock: @Sendable () -> Date

    init(store: any AppLockStoring, auth: any DeviceOwnerAuthing, clock: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.auth = auth
        self.clock = clock
        lock = AppLock(on: store.on)
        turnedItselfOff = store.turnedItselfOff
    }

    var on: Bool { lock.on }
    var covered: Bool { lock.covered }
    var canTurnOn: Bool { auth.canAsk() }

    /// Every change of the scene's phase. Background counts as inactive.
    func scene(active: Bool) {
        perform(lock.handle(active ? .becameActive(at: clock(), deviceCanAsk: auth.canAsk()) : .becameInactive(at: clock())))
    }

    /// The cover's button.
    func unlock() { perform(lock.handle(.unlockTapped)) }

    /// The switch. Turning it on runs one check first and turns on only if it passes; false when it did not.
    @discardableResult
    func set(on: Bool) async -> Bool {
        if on {
            guard auth.canAsk(), await auth.ask(reason: AppLockWords.reason) else { return false }
        }
        store.set(on: on)
        _ = lock.handle(.switched(on: on))
        return true
    }

    /// The strip line was read.
    func dismissTurnedOffLine() {
        turnedItselfOff = false
        store.set(turnedItselfOff: false)
    }

    private func perform(_ effect: AppLock.Effect) {
        switch effect {
        case .none: break
        case .ask:
            Diag.event(.appLockAsked)
            Task {
                let passed = await auth.ask(reason: AppLockWords.reason)
                if !passed { Diag.event(.appLockRefused) }
                _ = lock.handle(.asked(passed: passed))
            }
        case .turnedItselfOff:
            store.set(on: false)
            store.set(turnedItselfOff: true)
            turnedItselfOff = true
            Diag.event(.appLockTurnedItselfOff)
        }
    }
}
