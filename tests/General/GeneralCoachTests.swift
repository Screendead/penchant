import CoachPhone
import Store
import XCTest

@testable import Penchant

@MainActor final class GeneralCoachTests: XCTestCase {
    /// The server caches the guide as a system block: a byte that moves with the day empties the cache, and a route
    /// the build does not declare is a link the server must refuse.
    func testTheGuideExportIsTheSameOnAnyDayAndNamesOnlyDeclaredRoutes() throws {
        let day = try XCTUnwrap(DayKey(year: 2026, month: 3, day: 1))
        let export = AppGuide.export(today: day)
        XCTAssertEqual(export, AppGuide.export(today: day.adding(days: 200)))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: export) as? [String: [[String: Any]]])
        let routes = try XCTUnwrap(object["entries"]).compactMap { $0["route"] as? String }
        XCTAssertFalse(routes.isEmpty)
        let declared = CoachCaps.all.filter { $0.hasPrefix("route.") }.map { String($0.dropFirst(6)) }
        XCTAssertTrue(Set(routes).isSubset(of: declared), "\(Set(routes).subtracting(declared))")
        for name in declared where name != "habit" {
            XCTAssertNotNil(AppGuide.target(named: name, today: day), name)
        }
    }
}
