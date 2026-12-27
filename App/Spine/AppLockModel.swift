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
    /// Never chosen here: as the older app had it, so a journal locked there never opens unlocked.
    var on: Bool { defaults.object(forKey: Self.onKey) as? Bool ?? defaults.bool(forKey: OldApp.lockKey) }
    func set(on: Bool) { defaults.set(on, forKey: Self.onKey) }
    var turnedItselfOff: Bool { defaults.bool(forKey: Self.turnedOffKey) }
    func set(turnedItselfOff: Bool) { defaults.set(turnedItselfOff, forKey: Self.turnedOffKey) }
}

final class MemoryAppLockStore: AppLockStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var isOn: Bool
    private var turnedOff: Bool
    init(on: Bool = false, turnedItselfOff: Bool = false) {
        isOn = on
        turnedOff = turnedItselfOff
    }
    var on: Bool { lock.withLock { isOn } }
    func set(on: Bool) { lock.withLock { isOn = on } }
    var turnedItselfOff: Bool { lock.withLock { turnedOff } }
    func set(turnedItselfOff: Bool) { lock.withLock { turnedOff = turnedItselfOff } }
}

/// App lock for the window: `Engine.AppLock` fed by the scene, the device check and the switch. Made with the
/// session, before the first frame.
@MainActor @Observable final class AppLockModel {
    enum Switched: Equatable {
        case done
        case noPasscode
        /// The check was refused or cancelled.
        case notConfirmed
    }

    private(set) var lock: AppLock
    /// Set when the lock turned itself off; Today says so once (`AppLockWords.turnedItselfOff`).
    private(set) var turnedItselfOff: Bool
    /// Read from the device at launch, on each return and when the page opens: a passcode can be set or removed
    /// while Penchant is away.
    private(set) var canTurnOn: Bool
    private(set) var check: DeviceCheck
    /// The switch's check is on screen; a second flip waits for it.
    private(set) var switching = false

    @ObservationIgnored private let store: any AppLockStoring
    @ObservationIgnored private let auth: any DeviceOwnerAuthing
    @ObservationIgnored private let clock: @Sendable () -> Date
    /// The cover's check in flight.
    @ObservationIgnored private(set) var asking: Task<Void, Never>?

    init(store: any AppLockStoring, auth: any DeviceOwnerAuthing, clock: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.auth = auth
        self.clock = clock
        lock = AppLock(on: store.on)
        turnedItselfOff = store.turnedItselfOff
        let canAsk = auth.canAsk()
        canTurnOn = canAsk
        check = auth.deviceCheck()
    }

    var on: Bool { lock.on }
    var covered: Bool { lock.covered }

    /// Every change of the scene's phase. Background counts as inactive.
    func scene(active: Bool) {
        if active { readDevice() }
        perform(lock.handle(active ? .becameActive(at: clock(), deviceCanAsk: canTurnOn) : .becameInactive(at: clock())))
    }

    /// Delete account cleared the switch under this model, which would go on locking the sign-in page.
    func forgetIfCleared() {
        guard !store.on else { return }
        lock = AppLock(on: false)
        turnedItselfOff = store.turnedItselfOff
    }

    func readDevice() {
        let canAsk = auth.canAsk()
        canTurnOn = canAsk
        check = auth.deviceCheck()
    }

    /// The cover's button.
    func unlock() { perform(lock.handle(.unlockTapped)) }

    /// The switch. Turning it on runs one check first and turns on only if it passes.
    @discardableResult
    func set(on: Bool) async -> Switched {
        guard !switching else { return .notConfirmed }
        if on {
            readDevice()
            guard canTurnOn else { return .noPasscode }
            switching = true
            let passed = await auth.ask(reason: AppLockWords.switchReason)
            switching = false
            guard passed else { return .notConfirmed }
            dismissTurnedOffLine()
        }
        store.set(on: on)
        _ = lock.handle(.switched(on: on))
        return .done
    }

    /// Asked before the recovery key shows. True with the lock off: nothing on this phone asks for more than its own.
    func prove() async -> Bool {
        guard on else { return true }
        return await auth.ask(reason: AppLockWords.keyReason)
    }

    /// The line on Today was read.
    func dismissTurnedOffLine() {
        turnedItselfOff = false
        store.set(turnedItselfOff: false)
    }

    private func perform(_ effect: AppLock.Effect) {
        switch effect {
        case .none: break
        case .ask:
            Diag.event(.appLockAsked)
            asking = Task {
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
