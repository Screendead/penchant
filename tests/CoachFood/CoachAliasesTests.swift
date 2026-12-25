import Actions
import CoachPhone
import Store
import XCTest

@testable import Penchant

@MainActor final class CoachAliasesTests: XCTestCase {
    let aliases = CoachAliases(uid: "uid-me", partnerID: "uid-them", children: ["kid-a", "kid-b"])

    func testEachPersonHasOneNameBothWays() {
        XCTAssertEqual(aliases.alias("uid-me"), "you")
        XCTAssertEqual(aliases.alias("uid-them"), "partner")
        XCTAssertEqual(aliases.alias("kid-b"), "c2")
        XCTAssertNil(aliases.alias("someone-else"))
        XCTAssertEqual(aliases.member("you"), "uid-me")
        XCTAssertEqual(aliases.member("partner"), "uid-them")
        XCTAssertEqual(aliases.child("c1"), "kid-a")
        for unknown in ["c3", "c0", "c01", "c", "kid-a", "uid-me"] { XCTAssertNil(aliases.child(unknown), unknown) }
        XCTAssertNil(aliases.member("uid-them"))
        XCTAssertNil(CoachAliases(uid: "uid-me", partnerID: nil, children: []).member("partner"))
    }

    func testProposalsGetRealIdsAndAnUnknownNameIsRefused() {
        let cook = ProposedAction(
            tool: MealPlanSetCook.id.rawValue,
            input: .object(["planID": .string("p"), "mealID": .string("m"), "cooks": .array([.string("partner"), .string("you")])]))
        XCTAssertEqual(aliases.realIDs(cook)?.input["cooks"], .array([.string("uid-them"), .string("uid-me")]))
        let realID = ProposedAction(
            tool: MealPlanSetCook.id.rawValue,
            input: .object(["planID": .string("p"), "mealID": .string("m"), "cooks": .array([.string("uid-them")])]))
        XCTAssertNil(aliases.realIDs(realID))

        let child = ProposedAction(tool: ChildDraft.id.rawValue, input: .object(["childId": .string("c2"), "texture": .string("soft")]))
        XCTAssertEqual(aliases.realIDs(child)?.input["childId"], .string("kid-b"))
        XCTAssertEqual(aliases.realIDs(child)?.input["texture"], .string("soft"))
        XCTAssertNil(aliases.realIDs(ProposedAction(tool: ChildDraft.id.rawValue, input: .object(["childId": .string("c3")]))))
        let add = ProposedAction(tool: ChildDraft.id.rawValue, input: .object(["name": .string("Ada"), "born": .string("2024-01-02")]))
        XCTAssertEqual(aliases.realIDs(add), add)
    }

    /// Every food part of a household with a child, as the coach reads it, holds no member uid or child id.
    func testNoFoodPartNamesAPersonById() async throws {
        let journal = await PreviewJournal.model(.mealWeek)
        XCTAssertNotNil(journal.partnerID)
        XCTAssertFalse(journal.children.isEmpty)
        var sent = ""
        for name in TalkParts.food {
            guard let part = await TalkParts.part(name, journal: journal, health: false) else { continue }
            sent += String(decoding: try JSONEncoder().encode(part.value), as: UTF8.self)
        }
        let ids = [journal.uid, journal.partnerID!] + journal.children.map(\.id)
        for id in ids { XCTAssertFalse(sent.contains(id), id) }
        let household = try XCTUnwrap(FoodParts.household(journal)?.value)
        XCTAssertEqual(household["members"]?.array?.compactMap { $0["id"]?.string }, ["you", "partner"])
        XCTAssertEqual(household["children"]?.array?.first?["id"], .string("c1"))
        XCTAssertNil(household["children"]?.array?.first?["name"])
    }

    func testAProposalNamingSomeoneUnknownIsRefusedBeforeItRuns() async {
        let journal = await PreviewJournal.model(.mealWeek)
        let reply = Reply(
            text: "",
            actions: [
                ProposedAction(
                    tool: MealPlanSetCook.id.rawValue,
                    input: .object(["planID": .string("p"), "mealID": .string("m"), "cooks": .array([.string("grandma")])])),
                ProposedAction(tool: ChildDraft.id.rawValue, input: .object(["childId": .string("c4"), "texture": .string("soft")])),
            ])
        let kinds = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context(journal)).map(\.kind)
        XCTAssertEqual(
            kinds,
            [MealPlanSetCook.id, ChildDraft.id].map { .receipt(words: TalkReply.unknownName($0.rawValue), undo: nil, refused: true) })
    }

    func testTheCoachSetsTheCookByAlias() async throws {
        let journal = await PreviewJournal.model(.mealWeek)
        let tonight = try XCTUnwrap(journal.tonight)
        let reply = Reply(
            text: "",
            actions: [
                ProposedAction(
                    tool: MealPlanSetCook.id.rawValue,
                    input: .object([
                        "planID": .string(tonight.planID), "mealID": .string(tonight.ref.id), "cooks": .array([.string("partner")]),
                    ]))
            ])
        let kinds = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context(journal)).map(\.kind)
        guard case .receipt(_, _, false)? = kinds.first else { return XCTFail("\(kinds)") }
        XCTAssertEqual(journal.tonight?.cooks, [journal.partnerID!])
    }

    private func context(_ journal: JournalModel) -> PhoneTierContext {
        PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
    }
}
