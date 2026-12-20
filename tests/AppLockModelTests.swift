import Engine
import SwiftUI
import UIKit
import XCTest

@testable import Penchant

/// A phone whose passcode and answers a test sets as it goes.
private final class FakePhone: DeviceOwnerAuthing, @unchecked Sendable {
    var passcodeSet = true
    var answers: [Bool] = []
    private(set) var asked: [String] = []
    func canAsk() -> Bool { passcodeSet }
    func deviceCheck() -> DeviceCheck { passcodeSet ? .faceID : .passcode }
    func ask(reason: String) async -> Bool {
        asked.append(reason)
        return answers.isEmpty ? false : answers.removeFirst()
    }
}

@MainActor final class AppLockModelTests: XCTestCase {
    func testTheSwitchTurnsOnOnlyWhenItsCheckPasses() async {
        let store = MemoryAppLockStore()
        let phone = FakePhone()
        let model = AppLockModel(store: store, auth: phone)

        phone.answers = [false]
        let refused = await model.set(on: true)
        XCTAssertEqual(refused, .notConfirmed)
        XCTAssertFalse(model.on)
        XCTAssertFalse(store.on)

        phone.answers = [true]
        let passed = await model.set(on: true)
        XCTAssertEqual(passed, .done)
        XCTAssertTrue(model.on)
        XCTAssertTrue(store.on)
        XCTAssertFalse(model.covered)
        XCTAssertEqual(phone.asked, [AppLockWords.switchReason, AppLockWords.switchReason])

        let off = await model.set(on: false)
        XCTAssertEqual(off, .done)
        XCTAssertFalse(store.on)
        XCTAssertEqual(phone.asked.count, 2)
    }

    func testWithNoPasscodeTheSwitchRefusesWithoutAsking() async {
        let phone = FakePhone()
        phone.passcodeSet = false
        let model = AppLockModel(store: MemoryAppLockStore(), auth: phone)
        XCTAssertFalse(model.canTurnOn)
        let result = await model.set(on: true)
        XCTAssertEqual(result, .noPasscode)
        XCTAssertFalse(model.on)
        XCTAssertTrue(phone.asked.isEmpty)
    }

    func testLaunchIsCoveredAndUnlocksOnlyWhenTheCheckPasses() async {
        let phone = FakePhone()
        let model = AppLockModel(store: MemoryAppLockStore(on: true), auth: phone)
        XCTAssertTrue(model.covered)

        phone.answers = [false]
        model.scene(active: true)
        await model.asking?.value
        XCTAssertTrue(model.covered)
        XCTAssertEqual(model.lock.phase, .locked(asking: false))

        phone.answers = [true]
        model.unlock()
        await model.asking?.value
        XCTAssertFalse(model.covered)
        XCTAssertEqual(phone.asked, [AppLockWords.reason, AppLockWords.reason])
    }

    func testARemovedPasscodeTurnsTheLockOffUntilTheLineIsRead() {
        let store = MemoryAppLockStore(on: true)
        let phone = FakePhone()
        let model = AppLockModel(store: store, auth: phone)
        phone.passcodeSet = false
        model.scene(active: true)
        XCTAssertFalse(model.on)
        XCTAssertFalse(model.covered)
        XCTAssertFalse(store.on)
        XCTAssertTrue(store.turnedItselfOff)
        XCTAssertTrue(model.turnedItselfOff)

        XCTAssertTrue(AppLockModel(store: store, auth: phone).turnedItselfOff, "the line outlives a relaunch")
        model.dismissTurnedOffLine()
        XCTAssertFalse(model.turnedItselfOff)
        XCTAssertFalse(store.turnedItselfOff)
    }

    func testTurningItBackOnClearsTheLine() async {
        let store = MemoryAppLockStore(turnedItselfOff: true)
        let phone = FakePhone()
        phone.answers = [true]
        let model = AppLockModel(store: store, auth: phone)
        _ = await model.set(on: true)
        XCTAssertFalse(model.turnedItselfOff)
        XCTAssertFalse(store.turnedItselfOff)
    }

    /// The overlay cannot cover a sheet, a dialog or the share sheet; the window above them must show while locked
    /// and get out of the way once open.
    func testTheCoverWindowShowsWhileLockedAndHidesOnceOpen() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let phone = FakePhone()
        let model = AppLockModel(store: MemoryAppLockStore(on: true), auth: phone)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Color.clear.appLockCover(model))
        window.isHidden = false
        defer { window.isHidden = true }
        func coverShowing() -> Bool { scene.windows.contains { $0.windowLevel == .alert + 1 && !$0.isHidden } }

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(coverShowing())

        phone.answers = [true]
        model.unlock()
        await model.asking?.value
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(model.covered)
        XCTAssertFalse(coverShowing())
    }
}
