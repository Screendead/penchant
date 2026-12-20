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
        let declared = Set(CoachCaps.routes + CoachCaps.switchRoutes + CoachCaps.historyRoutes + CoachCaps.mealPlanRoutes + CoachCaps.accountRoutes + CoachCaps.patternRoutes)
        XCTAssertTrue(Set(routes).isSubset(of: declared), "\(Set(routes).subtracting(declared))")
        for name in CoachCaps.routes + CoachCaps.historyRoutes + CoachCaps.mealPlanRoutes + CoachCaps.accountRoutes + CoachCaps.patternRoutes where name != "habit" {
            XCTAssertNotNil(AppGuide.target(named: name, today: day), name)
        }
    }

    /// The server reads its own copy of `fixtures/coach/app-guide.json`, so the two must match byte for byte.
    func testTheGuideExportIsTheSharedFixture() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let fixture = try Data(contentsOf: root.appending(path: "fixtures/coach/app-guide.json"))
        let export = AppGuide.export(today: try XCTUnwrap(DayKey(year: 2026, month: 3, day: 1)))
        XCTAssertEqual(export, fixture, String(decoding: export, as: UTF8.self))
    }

    func testLookUpReadsNothingOutsideTheConsent() async {
        let journal = await PreviewJournal.model()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        let call = ToolCall(id: "1", tool: "look_up", input: .object(["part": .string("habits")]))

        let refused = await GeneralCoach().tool(call, areas: [.mood], context: context)
        XCTAssertEqual(refused.refused, "area")
        XCTAssertEqual(refused.output, .null)

        let read = await GeneralCoach().tool(call, areas: [.habits], context: context)
        XCTAssertNil(read.refused)
        XCTAssertEqual(read.areas, [.habits])
    }

    /// A reply never stands as a change that did not happen, and never lands blank.
    func testUnrunActionsAndUnbuiltLinksNeverPassAsDone() async {
        let journal = await PreviewJournal.model()
        let settings = SettingsModel(uid: "t", defaults: nil)
        let reply = Reply(
            text: "",
            blocks: [WireBlock(type: "link", id: "t", alt: "Trends", fields: .object(["target": .object(["route": .string("trends")])]))],
            actions: [ProposedAction(tool: "entry.log", input: .object([:]))])
        let kinds = GeneralCoach.blocks(reply, messageID: "m", journal: journal, settings: settings).map(\.kind)
        XCTAssertFalse(kinds.contains { if case .link = $0 { true } else { false } })
        XCTAssertTrue(kinds.contains { if case .receipt(_, nil, true) = $0 { true } else { false } })

        let empty = GeneralCoach.blocks(Reply(text: " "), messageID: "m", journal: journal, settings: settings)
        XCTAssertEqual(empty.map(\.kind), [.gate(.failed(.other, messageID: "m"))])
    }
}
