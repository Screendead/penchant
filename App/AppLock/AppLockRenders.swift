import Engine
import SwiftUI

enum AppLockRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("app-lock") { _ in AppLockScreen() },
            RenderCase("app-lock-on") { _ in AppLockScreen(lock: lock(on: true)) },
            RenderCase("app-lock-touch-id") { _ in AppLockScreen(lock: lock(check: .touchID)) },
            RenderCase("app-lock-passcode-only") { _ in AppLockScreen(lock: lock(check: .passcode)) },
            RenderCase("app-lock-not-confirmed") { _ in AppLockScreen(lock: lock(), problem: AppLockWords.notConfirmed) },
            RenderCase("app-lock-no-passcode") { _ in AppLockScreen(lock: lock(passcodeSet: false)) },
            RenderCase("app-lock-cover") { _ in AppLockCover(lock: lock(on: true)) },
            RenderCase("app-lock-cover-switcher") { _ in AppLockCover(lock: asking()) },
            RenderCase("today-app-lock-turned-off") { _ in
                TodayScreen().environment(\.appLockShown, lock(turnedItselfOff: true))
            },
        ]
    }

    @MainActor private static func lock(
        on: Bool = false, check: DeviceCheck = .faceID, passcodeSet: Bool = true, turnedItselfOff: Bool = false
    ) -> AppLockModel {
        AppLockModel(
            store: MemoryAppLockStore(on: on, turnedItselfOff: turnedItselfOff),
            auth: PreviewAppLockAuth(check: passcodeSet ? check : .passcode, passcodeSet: passcodeSet))
    }

    /// The system's sheet is up: the cover without its button, as the switcher's snapshot also shows it.
    @MainActor private static func asking() -> AppLockModel {
        let lock = lock(on: true)
        lock.scene(active: true)
        return lock
    }
}

/// A phone whose check asks for `check`, passing every time unless told not to.
struct PreviewAppLockAuth: DeviceOwnerAuthing, DeviceCheckNaming {
    var check: DeviceCheck = .faceID
    var passcodeSet = true
    var passes = true
    func canAsk() -> Bool { passcodeSet }
    func ask(reason: String) async -> Bool { passes }
    func deviceCheck() -> DeviceCheck { check }
}
