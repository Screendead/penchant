import Actions
import CoachPhone
import Store
import XCTest

@testable import Penchant

@MainActor final class FoodCoachTests: XCTestCase {
    /// The server's `meal.log` shape (functions/coach_turn/turn.js `MEAL`): `time` null and five nutrients per item.
    func testAServerMealProposalBecomesAReviewRowAndWritesNothing() async throws {
        let journal = await PreviewJournal.model(.switchBuild)
        let before = journal.meals.count
        let nutrients = WireValue.object(
            ["kcal": .number(380), "proteinG": .number(31), "carbG": .number(40), "fatG": .number(9), "fibreG": .number(5)])
        let input = WireValue.object([
            "day": .string(journal.today.text), "time": .null, "text": .string("porridge and 2 coffees"),
            "items": .array([
                .object([
                    "name": .string("Porridge"), "amount": .number(1), "unit": .string("serving"), "nutrients": nutrients,
                ])
            ]),
        ])
        let outcome = await FoodCoach.dispose(ProposedAction(tool: "meal.log", input: input), journal: journal)
        guard case .review(let row) = outcome, case .meal(let meal) = row.kind else {
            return XCTFail("\(outcome)")
        }
        XCTAssertNil(meal.time)
        XCTAssertEqual(meal.items.first?.nutrients?["proteinG"], 31)
        XCTAssertTrue(row.ticked)
        XCTAssertEqual(journal.meals.count, before)
    }

    /// `meal.fix` waits on the meal's page; a meal that is not there is refused in the action's words.
    func testAMealChangeWaitsOnThePersonAndAMissingMealIsRefused() async {
        let journal = await PreviewJournal.model(.switchBuild)
        let fix = ProposedAction(tool: "meal.fix", input: .object(["mealId": .string("seed-meal"), "time": .string("07:00")]))
        let waiting = await FoodCoach.dispose(fix, journal: journal)
        XCTAssertEqual(waiting, .confirm(mealID: "seed-meal", label: "Change it"))
        XCTAssertEqual(journal.meals.first { $0.id == "seed-meal" }?.meal.time, "08:10")

        let gone = ProposedAction(tool: "meal.delete", input: .object(["mealId": .string("nope")]))
        guard case .refused = await FoodCoach.dispose(gone, journal: journal) else { return XCTFail() }
    }

    func testFoodIsReadOnlyUnderTheFoodTickAndOnlyForFoodWords() async {
        let journal = await PreviewJournal.model(.switchBuild)
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        let call = ToolCall(id: "1", tool: "look_up", input: .object(["part": .string("meals")]))
        let refused = await FoodCoach().tool(call, areas: [.habits], context: context)
        XCTAssertEqual(refused.refused, "area")
        XCTAssertEqual(refused.output, .null)
        let read = await FoodCoach().tool(call, areas: [.food], context: context)
        XCTAssertEqual(read.areas, [.food])
        XCTAssertNotEqual(read.output, .null)

        let mood = await FoodCoach().parts(CoachAsk(text: "why am I so tired?"), attach: [], context: context)
        XCTAssertTrue(mood.isEmpty)
        let food = await FoodCoach().parts(CoachAsk(text: "how much protein today?"), attach: [], context: context)
        XCTAssertEqual(food["meals"]?.area, .food)
    }
}
