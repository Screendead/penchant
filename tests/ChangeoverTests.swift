import Actions
import Engine
import Store
import XCTest

@testable import Penchant

/// Installed over the older app, this one takes over what it kept on the phone, and changes none of it.
@MainActor final class ChangeoverTests: XCTestCase {
    private let suite = "changeover-tests"
    private var defaults: UserDefaults!
    private var folder: URL!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    func testItsSettingsAreTakenAndAgainOnlyWhereChangedThere() {
        for (key, value) in [
            "theme": "terminal", "reduceMotion": "full", "appearance": "dark", "checkIns.enabled": true, "checkIns.frequency": "hourly",
            "checkIns.start": 480, "checkIns.end": 1380, "moodPrompts.atEntries": "never", "preview.mood": true, "urge.checkIn": true,
            "weighInNotice.u": #"{"on":true,"weekday":3,"minute":450}"#,
        ] as [String: Any] { defaults.set(value, forKey: "flutter." + key) }
        SettingsModel.take(["theme": .name("paper")], for: "u", in: defaults)
        defaults.set(false, forKey: JournalModel.moodKey("u"))
        OldApp(defaults: defaults).takeSettings("u")

        let settings = SettingsModel(uid: "u", defaults: defaults)
        XCTAssertEqual(settings.name(.theme), "terminal", "the app they come from, not one chosen here before it")
        XCTAssertEqual(settings.motion, .full)
        XCTAssertEqual(settings.checkInPace, .hourly)
        XCTAssertEqual(settings.number(.checkInWindowStart), 480)
        XCTAssertEqual(settings.number(.checkInWindowEnd), 1380)
        XCTAssertEqual(settings.moodPrompts, .never)
        XCTAssertTrue(settings.isOn(.stillThereReminders))
        XCTAssertEqual(settings.number(.weighInDay), 3)
        XCTAssertEqual(settings.number(.weighInTime), 450)
        XCTAssertEqual(defaults.object(forKey: JournalModel.moodKey("u")) as? Bool, true)

        SettingsModel.take(["theme": .name("paper")], for: "u", in: defaults)
        OldApp(defaults: defaults).takeSettings("u")
        XCTAssertEqual(SettingsModel(uid: "u", defaults: defaults).name(.theme), "paper", "chosen here since")

        defaults.set("everyTime", forKey: "flutter.moodPrompts.atEntries")
        OldApp(defaults: defaults).takeSettings("u")
        let after = SettingsModel(uid: "u", defaults: defaults)
        XCTAssertEqual(after.moodPrompts, .always, "changed there in a spell back on it")
        XCTAssertEqual(after.name(.theme), "paper", "not touched there")
        XCTAssertEqual(defaults.string(forKey: "flutter.theme"), "terminal", "the older app's own are left")
    }

    func testAJournalLockedThereOpensLocked() {
        let store = DefaultsAppLockStore(defaults: defaults)
        XCTAssertFalse(store.on)
        defaults.set(true, forKey: "flutter.appLock")
        XCTAssertTrue(store.on)
        store.set(on: false)
        XCTAssertFalse(store.on, "switched off here")
    }

    func testItsLettersGuessesAndWaitingTapsAreBroughtOverOnce() async throws {
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let model = await PreviewJournal.model()
        let source = PreviewSource(uid: model.uid, store: PreviewStore(sealer: sealer, start: Date()), deviceFiles: folder.appending(path: "new"))
        let journal = JournalModel(source: source)
        defer { journal.close() }
        await journal.firstLoad()
        await journal.run(HabitCreate.self, .init(name: "Coffee"), confirmed: true)
        for _ in 0..<200 where journal.habits.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        let habit = try XCTUnwrap(journal.habits.first).id
        let old = OldApp(defaults: defaults, files: folder)

        func seal(_ json: String, _ name: String) throws {
            let context = SealContext.deviceFile(uid: journal.uid, name: name)
            let url = old.folder(journal.uid).appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try sealer.sealFile(Data(json.utf8), context: context).write(to: url)
        }
        try seal(
            #"{"v":1,"letters":[{"id":"0123456789abcdef","writtenAt":1766000000000,"from":1765000000000,"to":1766000000000,"shortened":false,"counts":{"entries":1,"entryNotes":0,"dayNotes":0,"followUps":0,"leftOut":0},"sections":[],"toTest":[],"withheld":0}]}"#,
            "letters")
        try seal(
            #"{"v":1,"calls":[{"weekStart":"2026-11-16","madeAt":"2026-11-16T09:12:30.123456Z","items":[{"id":"\#(habit)","lo":2,"mid":4,"hi":7}]}]}"#,
            "call-it")

        old.takeLetters(journal)
        XCTAssertEqual(LettersFile.read(journal.deviceFile(.letters)?.read()).map(\.id), ["0123456789abcdef"])
        journal.deviceFile(.letters)?.write(LettersFile.payload([]))
        try seal(String(data: try sealer.openFile(Data(contentsOf: old.folder(journal.uid).appending(path: "letters")), context: SealContext.deviceFile(uid: journal.uid, name: "letters")), encoding: .utf8)!, "letters")
        old.takeLetters(journal)
        XCTAssertTrue(LettersFile.read(journal.deviceFile(.letters)?.read()).isEmpty, "deleted here, so it stays deleted")

        await old.takeGuesses(journal)
        let weeks = await journal.allRecords(.calls).compactMap(\.weekCalls)
        XCTAssertEqual(weeks.map(\.week), ["2026-11-16"])
        XCTAssertEqual(weeks.first?.guesses.first?.high, 7)

        let at = (Date().timeIntervalSince1970 - 600) * 1000
        try Data(#"[{"op":"log","id":"tap1","uid":"\#(journal.uid)","viceID":"\#(habit)","createdAt":\#(at)},{"op":"log","id":"tap2","uid":"someone","viceID":"\#(habit)","createdAt":\#(at)}]"#.utf8)
            .write(to: folder.appending(path: "log-queue.json"))
        await old.takeQueue(journal, from: folder)
        var entry = await journal.entry(byID: "tap1")
        XCTAssertNotNil(entry)
        entry = await journal.entry(byID: "tap2")
        XCTAssertNil(entry, "another person's")
        await journal.run(EntryDelete.self, .init(entryId: "tap1"), confirmed: true)
        await old.takeQueue(journal, from: folder)
        entry = await journal.entry(byID: "tap1")
        XCTAssertNil(entry, "deleted here, so it is not logged again")
    }

    func testATapOnOneOfItsNotificationsOpensItsPlace() {
        let checkIn = OldApp.tap(payload: "check-in:abc:1766000000000", action: "check-in-4", id: "5001")
        XCTAssertEqual(checkIn, NotificationTap(id: "abc", kind: .checkIn, answer: 4, askedAt: Date(timeIntervalSince1970: 1_766_000_000)))
        XCTAssertEqual(OldApp.tap(payload: "urge:u1", action: "urge-passed", id: "3000")?.outcome, .passed)
        XCTAssertEqual(OldApp.tap(payload: "train-weigh-in", action: "x", id: "6080")?.kind, .weighIn)
        XCTAssertNil(OldApp.tap(payload: "train-weigh-in", action: "weigh-in-later", id: "6080"))
        XCTAssertEqual(OldApp.tap(payload: "heavy-day:2026-12-26", action: "x", id: "3")?.id, "2026-12-26")
    }
}
