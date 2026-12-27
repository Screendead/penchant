import Actions
import CoachPhone
import Store
import XCTest

@testable import Penchant

@MainActor final class FoodCoachTests: XCTestCase {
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
        let blocks = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context(journal))
        XCTAssertEqual(MealPlanning.days, [day, later])
        guard case .link(_, .flow(.planDay(let id)), _)? = blocks.last?.kind, blocks.count == 2,
            case .day(let held, let inputs)? = MealPlanning.waiting[id]
        else { return XCTFail("\(blocks)") }
        XCTAssertEqual(held, day)
        XCTAssertEqual(inputs.map(\.slot), ["dinner"])
        XCTAssertEqual(inputs.map(\.dish.name), ["Risotto"])
        XCTAssertEqual(journal.mealPlans.count, plansBefore)
        XCTAssertEqual(MealPlanning.next(after: day, journal: journal), later)
    }

    private func context(_ journal: JournalModel) -> PhoneTierContext {
        PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
    }
}
