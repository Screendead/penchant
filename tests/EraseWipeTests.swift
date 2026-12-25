import Store
import XCTest

@testable import Penchant

/// What delete account clears from this phone past the sealed folder (`DeviceFilesTests`) and the store's own steps
/// (`EraseEmulatorTests`).
@MainActor final class EraseWipeTests: XCTestCase {
    private let uid = "aB3dE5fG7hJ9kL1mN3pQ5rS7tU9v"
    private let other = "zY8xW6vU4tS2rQ1pN9mL7kJ5hG3f"

    func testEverySettingGoesButTheSystemsAndAnotherSignIns() throws {
        let name = "EraseWipeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let mine = [
            "setting.\(uid).theme", "firstRunDone.\(uid)", "appLock.on", "watch.taken", "screenTime.selection",
            "flutter.reminder_hours", "a key added next year",
        ]
        let kept = ["setting.\(other).theme", "journalKeyUnpublished.\(other)", "AppleLanguages"]
        for key in mine + kept { defaults.set(["en"], forKey: key) }
        LiveAccount.wipeDefaults(uid: uid, items: EraseTable.DeviceItem.allCases, in: defaults)
        XCTAssertEqual(Set(defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? []), Set(kept))
    }

    /// The switch is cleared from the phone while the model still holds it on: the sign-in page must not stay locked.
    func testAppLockGoesWithItsSwitch() {
        let store = MemoryAppLockStore(on: true, turnedItselfOff: true)
        let model = AppLockModel(store: store, auth: PreviewDeviceOwnerAuth())
        model.forgetIfCleared()
        XCTAssertTrue(model.on)
        store.set(on: false)
        store.set(turnedItselfOff: false)
        model.forgetIfCleared()
        XCTAssertFalse(model.on)
        XCTAssertFalse(model.covered)
        XCTAssertFalse(model.turnedItselfOff)
    }

    func testLooseFilesGoAndTheFrameworksStay() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path: "EraseWipeTests-\(UUID())")
        defer { try? fm.removeItem(at: home) }
        let gone = [
            "tmp/penchant-export/entries.csv", "tmp/report-1/penchant-report.pdf", "Library/Caches/health-anchors/\(uid)/steps",
            "Library/Caches/sealed/x/insights", "Library/Caches/health-sync.json",
            "Library/SplashBoard/Snapshots/com.screendead.penchant - {DEFAULT GROUP}/x.ktx",
            "Library/Application Support/queued-writes-demo.json", "Library/Application Support/sealed/x/plan",
        ]
        let stays = ["Library/Application Support/journal/erase-mark.json", "Library/Application Support/firestore/x/main/LOG"]
        for path in gone + stays {
            let url = home.appending(path: path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        try LooseFiles.wipe(home: home)
        XCTAssertEqual(gone.filter { fm.fileExists(atPath: home.appending(path: $0).path) }, [])
        XCTAssertEqual(stays.filter { fm.fileExists(atPath: home.appending(path: $0).path) }, stays)
    }

    /// An export left by a quit under its share sheet, and iOS's copy of the last message to the coach.
    func testALaunchClearsWhatWasLeftInPlainText() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path: "PlainFilesTests-\(UUID())")
        let cache = URLCache.shared
        defer {
            URLCache.shared = cache
            try? fm.removeItem(at: home)
        }
        let gone = [
            "tmp/penchant-export/penchant-export.json", "tmp/report-1/penchant-report.pdf", "Library/Caches/app/Cache.db",
            "Library/Caches/app/Cache.db-wal", "Library/Caches/app/fsCachedData/1",
            // The Flutter app's.
            "Library/Caches/00000000-0000-4000-8000-000000000001/penchant-export-2026-01-01.json",
            "Library/Caches/health-sync.json",
        ]
        let kept = [
            "Library/Caches/00000000-0000-4000-8000-000000000002/other.bin", "Library/Caches/sealed/insights",
            "Library/Application Support/journal/outbox/1",
        ]
        for path in gone + kept {
            let url = home.appending(path: path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        PlainFiles.clear(home: home, bundle: "app")
        XCTAssertEqual(gone.filter { fm.fileExists(atPath: home.appending(path: $0).path) }, [])
        XCTAssertEqual(kept.filter { !fm.fileExists(atPath: home.appending(path: $0).path) }, [])
        XCTAssertEqual(URLCache.shared.diskCapacity, 0)
    }
}
