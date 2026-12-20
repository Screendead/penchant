import Engine
import Store
import XCTest

@testable import Penchant

@MainActor final class PatternsReportTests: XCTestCase {
    func testTheReportWaitsOutTheHourAfterItsLastRun() {
        let ran = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(PatternsModel.waitUntil(ranAt: nil, now: ran))
        XCTAssertEqual(PatternsModel.waitUntil(ranAt: ran, now: ran.addingTimeInterval(600)), ran.addingTimeInterval(3600))
        XCTAssertNil(PatternsModel.waitUntil(ranAt: ran, now: ran.addingTimeInterval(3600)))
    }

    func testHealthDaysKeepOnlyWhatHealthGave() throws {
        let daily = HealthDaily(days: [
            "2026-12-18": ["stepCount": 8000, "sleepAsleep": 420, "bodyMass": 80],
            "2026-12-19": ["heartRateVariabilitySDNN": 40],
            "2026-12-20": ["bodyMass": 80],
        ])
        let days = try XCTUnwrap(ReportInputs.health(daily))
        XCTAssertEqual(days.map(\.day.text), ["2026-12-18", "2026-12-19"])
        XCTAssertEqual(days[0].values, [.stepCount: 8000, .sleepAsleep: 420])
        XCTAssertEqual(days[1].values, [.hrv: 40])
        XCTAssertNil(ReportInputs.health(HealthDaily(days: ["2026-12-20": ["bodyMass": 80]])))
        XCTAssertNil(ReportInputs.health(nil))
    }

    func testAMealIsPlacedByItsDayAndAFigureNotGivenStaysUnknown() throws {
        let zone = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)
        let day = try XCTUnwrap(DayKey(parsing: "2026-12-18"))
        let item: JSONValue = .object(JSONObject([
            "name": .string("Porridge"), "food": .bool(true), "amount": .int(80), "unit": .string("g"),
            "nutrients": .object(JSONObject(["kcal": .int(300)])),
        ]))
        let loggedNextDay = Int64(zone.start(of: day.adding(days: 1)).timeIntervalSince1970 * 1000)
        let meal = try XCTUnwrap(Meal.read(.object(JSONObject([
            "day": .string(day.text), "text": .string("Porridge"), "items": .array([item]), "at": .int(loggedNextDay),
        ]))))
        let moments = ReportInputs.meals([meal], days: zone)
        XCTAssertEqual(moments.count, 1)
        XCTAssertEqual(moments[0].kcal, 300)
        XCTAssertNil(moments[0].caffeineMg)
        XCTAssertNil(moments[0].alcoholG)
        XCTAssertEqual(moments[0].kinds, ["Porridge"])
        XCTAssertFalse(moments[0].timed)
        XCTAssertEqual(moments[0].at, zone.start(of: day).addingTimeInterval(12 * 3600))
    }

    func testAShownFindingIsNewNoLongerAndTheRecordIsSealed() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let source = PreviewSource(uid: "u", store: PreviewStore(sealer: sealer, start: Date()), deviceFiles: dir)
        let journal = JournalModel(source: source)
        let link = PatternLink(
            source: .load, target: .habit("wine"), lag: .sameDay, directed: true, effect: 0.4, interval: 0.1...0.7,
            falseSignRate: 0.02, grade: .consistent, failed: [], rows: 120, heldFixed: .basics)
        let fresh = Pattern(id: "load>wine", link: link, isNew: true)
        let patterns = PatternsModel(report: InsightsReport(asOf: journal.today, patterns: [fresh]))

        patterns.shown(fresh, journal)
        XCTAssertEqual(patterns.report?.patterns.first?.isNew, false)
        let raw = try Data(contentsOf: dir.appending(path: "patterns-seen"))
        XCTAssertNil(raw.range(of: Data("load>wine".utf8)))
        journal.close()

        let again = JournalModel(source: source)
        XCTAssertEqual(PatternsModel().seen(again), ["load>wine"])
        XCTAssertEqual(PatternsModel.marking(InsightsReport(asOf: again.today, patterns: [fresh]), seen: ["load>wine"])
            .patterns.first?.isNew, false)
        again.close()
    }

    func testAHealthRefreshWithinTheHourWaitsForItAndOneDuringARunIsKeptForAfter() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let source = PreviewSource(uid: "u", store: PreviewStore(sealer: sealer, start: Date()), deviceFiles: dir)
        let journal = JournalModel(source: source)
        defer { journal.close() }
        let patterns = PatternsModel()
        journal.patterns = patterns
        let upkeep = journal.reportUpkeep
        upkeep.ranAt = journal.clock().addingTimeInterval(-600)
        journal.healthFiles.daily?.write(HealthDaily(days: ["2026-12-18": ["stepCount": 8000]]))

        upkeep.running = true
        journal.healthFiles.refreshed()
        for _ in 0..<200 where !upkeep.healthPending { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(upkeep.healthPending)
        XCTAssertNil(upkeep.waiting)

        upkeep.running = false
        upkeep.healthPending = false
        await patterns.healthChanged(journal)
        let waiting = try XCTUnwrap(upkeep.waiting)
        await patterns.healthChanged(journal)
        XCTAssertTrue(upkeep.waiting == waiting)
    }
}
