import Store
import XCTest

@testable import Penchant

@MainActor final class DiagnosticsTests: XCTestCase {
    private func temporary() -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    func testTheLogIsKeptSealedReloadedAndForgotten() async throws {
        let dir = temporary()
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let file = SealedDeviceFile(directory: dir, uid: "u", name: DiagLogFile.name, sealer: sealer)
        let first = LiveDiagnostics(folder: dir.appending(path: "bundles"), flushDelay: 0)
        // Before the key loads: kept in memory, then joins the file on attach.
        first.record(DiagEvent(at: Date(), code: .writeRejected, values: ["collection": .reason("activities")]))
        first.attach(file)
        first.waitForWrites()

        let raw = try Data(contentsOf: file.url)
        XCTAssertNil(raw.range(of: Data("writes.rejected".utf8)))
        let stored = try XCTUnwrap(file.read().flatMap { try? JSON.decode($0) }.flatMap(DiagLogFile.read))
        XCTAssertEqual(stored.events.map(\.code), [.writeRejected])
        XCTAssertEqual(stored.events.first?.run, first.run)
        XCTAssertEqual(stored.runs[first.run]?.build, first.build)

        let next = LiveDiagnostics(folder: dir.appending(path: "bundles"), flushDelay: 0)
        next.attach(file)
        next.record(DiagEvent(at: Date(), code: .exportStarted))
        let recent = await next.recent(area: nil)
        XCTAssertEqual(recent.map(\.code), [.exportStarted, .writeRejected])

        await next.forget()
        next.record(DiagEvent(at: Date(), code: .exportFinished))
        next.waitForWrites()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path(percentEncoded: false)))
        let afterForget = await next.recent(area: nil)
        XCTAssertEqual(afterForget.map(\.code), [.exportFinished])
    }

    func testAnotherJournalsFileStartsFromThatFileAlone() async throws {
        let dir = temporary()
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let diagnostics = LiveDiagnostics(folder: dir.appending(path: "bundles"), flushDelay: 0)
        diagnostics.attach(SealedDeviceFile(directory: dir.appending(path: "a"), uid: "a", name: DiagLogFile.name, sealer: sealer))
        diagnostics.record(DiagEvent(at: Date(), code: .healthSync))
        diagnostics.attach(SealedDeviceFile(directory: dir.appending(path: "b"), uid: "b", name: DiagLogFile.name, sealer: sealer))
        let recent = await diagnostics.recent(area: nil)
        XCTAssertTrue(recent.isEmpty)
    }

    func testAStateBundleHoldsTheFrozenSectionsAndNothingWritten() async throws {
        let dir = temporary()
        let journal = await PreviewJournal.model()
        let diagnostics = LiveDiagnostics(folder: dir, flushDelay: 0)
        diagnostics.record(DiagEvent(at: Date(), code: .coachTurnFailed, values: ["reason": .reason("offline")]))

        let made = await diagnostics.bundle(.state, journal: journal)
        let url = try XCTUnwrap(made)
        XCTAssertTrue(url.lastPathComponent.hasPrefix("penchant-debug-"))
        XCTAssertTrue(url.lastPathComponent.hasSuffix("-state.json"))
        let bundle = try XCTUnwrap(JSON.decode(Data(contentsOf: url)).object)
        XCTAssertEqual(bundle["schemaVersion"], .int(1))
        XCTAssertEqual(bundle["scope"], .string("state"))
        let sections = try XCTUnwrap(bundle["sections"]?.object)
        XCTAssertEqual(sections.keys, ["build", "settings", "collections", "sealing", "events"])
        XCTAssertEqual(sections["events"]?.object?["events"]?.array?.first?.object?["c"], .string("coach.turn.failed"))
        let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        for habit in journal.habits { XCTAssertFalse(text.contains(habit.name), habit.name) }

        await diagnostics.discard(url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    func testAFullBundleCarriesTheJournalInTheStoredShape() async throws {
        let dir = temporary()
        let journal = await PreviewJournal.model()
        let diagnostics = LiveDiagnostics(folder: dir, flushDelay: 0)
        let made = await diagnostics.bundle(.full, journal: journal)
        let url = try XCTUnwrap(made)
        XCTAssertTrue(url.lastPathComponent.hasSuffix("-full.json"))
        let sections = try XCTUnwrap(JSON.decode(Data(contentsOf: url)).object?["sections"]?.object)
        let vices = try XCTUnwrap(sections["full.vices"]?.array)
        XCTAssertEqual(vices.count, journal.habits.count)
        let first = try XCTUnwrap(vices.first?.object)
        XCTAssertEqual(first["id"], .string(journal.habits[0].id))
        XCTAssertEqual(first["data"]?.object?["name"], .string(journal.habits[0].name))
        XCTAssertNotNil(first["data"]?.object?["createdAt"]?.object?["$ts"])
        XCTAssertEqual(sections["full.activities"]?.array?.count, journal.entries.count)
        await diagnostics.discard(url)
    }

    func testStateSettingsNameNoUidAndHoldNoText() throws {
        let domain = "diagnostics-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(true, forKey: "coachOn.u1")
        defaults.set(3, forKey: "count")
        defaults.set("A private sentence", forKey: "draft.u1")
        defaults.set(["a", "b"], forKey: "list")
        let context = DiagContext(
            journal: nil, log: .null, run: "r", build: "1", now: Date(), defaults: defaults, domain: domain)
        let state = try StateSections.settings(context, full: false).object
        XCTAssertEqual(state?["coachOn.u1"], .bool(true))
        XCTAssertEqual(state?["count"], .int(3))
        XCTAssertEqual(state?["draft.u1"], .string("text(18)"))
        XCTAssertEqual(state?["list"], .string("list(2)"))
        let full = try StateSections.settings(context, full: true).object
        XCTAssertEqual(full?["draft.u1"], .string("A private sentence"))
    }

    func testASectionThatThrowsHoldsOnlyItsErrorsType() {
        struct Broke: Error { let message = "secret" }
        let context = DiagContext(journal: nil, log: .null, run: "r", build: "1", now: Date())
        let sections = [
            DiagSection(id: "broken") { _ in throw Broke() }, DiagSection(id: "fine") { _ in .bool(true) },
            DiagSection(id: "full.thing") { _ in .bool(true) },
        ]
        let out = DiagSections.collect(.state, context, sections: sections)
        XCTAssertEqual(out.keys, ["broken", "fine"])
        XCTAssertEqual(out["broken"], .object(JSONObject(["error": .string("Broke")])))
    }

    func testTheBundleIsNamedAsTheFrozenAppNamesIt() {
        let at = Date(timeIntervalSince1970: 1_797_066_720)
        let name = DiagSections.fileName(build: "212", at: at, scope: .full, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(name, "penchant-debug-212-20261212-0912-full.json")
    }

    /// Every package the app links travels with its licence, and the fonts with the OFL.
    func testEveryLinkedPackageAndTheFontsHaveTheirLicenceInTheBundle() throws {
        let resolved = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/Store/Package.resolved")
        let pins = try XCTUnwrap(JSON.decode(Data(contentsOf: resolved)).object?["pins"]?.array)
        let identities = pins.compactMap { $0.object?["identity"]?.string }
        XCTAssertFalse(identities.isEmpty)
        let licences = Licences.all
        let names = Set(licences.map(\.name))
        for identity in identities { XCTAssertTrue(names.contains(identity), identity) }
        XCTAssertEqual(licences.first?.name, "Red Hat fonts")
        XCTAssertEqual(licences.first?.kind, "SIL Open Font License 1.1")
        XCTAssertEqual(licences.first { $0.name == "firebase-ios-sdk" }?.kind, "Apache 2.0")
        XCTAssertEqual(licences.first { $0.name == "nanopb" }?.kind, "zlib")
        XCTAssertEqual(licences.first { $0.name == "leveldb" }?.kind, "BSD 3-Clause")
        XCTAssertFalse(licences.contains { $0.kind == "Licence" })
        let ofl = try String(contentsOf: resolved.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "assets/fonts/OFL.txt"), encoding: .utf8)
        XCTAssertEqual(licences.first?.text, ofl)
    }

    func testEveryCodeHasWords() {
        let words = DiagCode.allCases.map(DiagnosticsWords.what)
        XCTAssertEqual(Set(words).count, words.count)
        XCTAssertEqual(DiagnosticsWords.carried(["ms": .milliseconds(840), "code": .reason("offline")]), "code offline · 840 ms")
    }
}
