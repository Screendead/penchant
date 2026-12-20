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

    /// A planning reply holds the days asked for and one day's dishes behind a card; nothing is saved before Keep.
    func testAPlanReplyHoldsItsDaysAndOneDayWaitsForKeep() async {
        let journal = await PreviewJournal.model(.switchBuild)
        let plansBefore = journal.mealPlans.count
        let day = journal.today.adding(days: 1)
        let later = journal.today.adding(days: 2)
        let dinner = { (on: DayKey, name: String) -> ProposedAction in
            ProposedAction(
                tool: "mealPlan.editMeal",
                input: .object([
                    "day": .string(on.text), "slot": .string("dinner"),
                    "dish": .object([
                        "name": .string(name), "servings": .number(2),
                        "per": .object(["kcal": .number(500), "proteinG": .number(30), "carbG": .number(40), "fatG": .number(20), "fibreG": .number(5)]),
                        "minutes": .number(30), "ingredients": .array([.object(["name": .string("Rice"), "amount": .number(200), "unit": .string("g")])]),
                        "steps": .array([.string("Cook."), .string("Stir."), .string("Serve.")]),
                    ]),
                ]))
        }
        let days = WireBlock(type: "mealDays", id: "b1", alt: "Two dinners", fields: .object(["days": .array([.string(day.text), .string(later.text)])]))
        let reply = Reply(text: "Risotto tomorrow.", blocks: [days], actions: [dinner(day, "Risotto"), dinner(later, "Chilli")])
        let done = await FoodCoach.proposals(reply, journal: journal)
        XCTAssertEqual(MealPlanning.days, [day, later])
        XCTAssertEqual(done.count, 1)
        guard case .planDay(let id, let held, let slots) = done.first, case .day(_, let inputs)? = MealPlanning.waiting[id] else {
            return XCTFail("\(done)")
        }
        XCTAssertEqual(held, day)
        XCTAssertEqual(slots, ["dinner"])
        XCTAssertEqual(inputs.map(\.dish.name), ["Risotto"])
        XCTAssertEqual(journal.mealPlans.count, plansBefore)
        XCTAssertEqual(MealPlanning.next(after: day, journal: journal), later)
    }
}
