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

    func testAMealIsPlacedByItsDay() throws {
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
        XCTAssertEqual(moments[0].kinds, ["Porridge"])
        XCTAssertEqual(moments[0].at, zone.start(of: day).addingTimeInterval(12 * 3600))
    }
}
