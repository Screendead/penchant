import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// A drink the coach read is one row, food and entry both, from the card to the day's sums.
@MainActor final class CountedTests: XCTestCase {
    private func rows(_ journal: JournalModel, habit: String) -> [ReviewItem] {
        let input = WireValue.object([
            "day": .string(journal.today.text), "time": .string(journal.timeWords(journal.clock())), "text": .string("Spiced wine"),
            "items": .array([
                .object([
                    "name": .string("Spiced wine"), "amount": .number(250), "unit": .string("ml"),
                    "nutrients": .object(["kcal": .number(228), "proteinG": .number(0), "carbG": .number(22), "alcoholG": .number(20)]),
                    "counts": .array([
                        .object(["habitId": .string(habit), "quantity": .number(1), "note": .string("at the market")])
                    ]),
                ])
            ]),
        ])
        return CoachMeal.rows(
            Reply(text: "", actions: [ProposedAction(tool: "meal.log", input: input)]), heard: "mug of spiced wine at the market", journal: journal)
    }

    func testADrinkIsOneRowSavedAsFoodAndAnEntry() async throws {
        let journal = await PreviewJournal.model(.switchBuild)
        let wine = try XCTUnwrap(journal.habits.first { $0.name == "Wine" })
        var row = try XCTUnwrap(rows(journal, habit: wine.id).first)

        let said = journal.words(row)
        XCTAssertEqual(said.title, "Spiced wine")
        XCTAssertEqual(said.counts, "Wine, \(journal.amountWords(1, of: wine))")
        let detail = try XCTUnwrap(said.detail).replacing("\u{00A0}", with: " ")
        XCTAssertTrue(detail.contains("~250 ml · ~228 kcal"), detail)
        XCTAssertFalse(detail.contains("protein"), detail)
        XCTAssertEqual(ChangeMark(row.kind.did, journal), .habit(slot: journal.slot(of: wine.id)))

        row.quantity = 2
        XCTAssertEqual(row.quantity, 2)
        guard case .meal(let two) = row.kind else { return XCTFail("\(row.kind)") }
        XCTAssertEqual(two.items[0].amount, 500)
        XCTAssertEqual(two.items[0].nutrients?["kcal"], 456)

        let units = journal.alcoholUnits(on: journal.today) ?? 0
        let marks = journal.rimMarks(on: journal.today).count
        let blocks = await PhoneTier.save([row], spoken: false, journal: journal)
        XCTAssertTrue(blocks.contains { if case .receipt(_, .some, false) = $0.kind { true } else { false } }, "\(blocks)")
        for _ in 0..<100 where !journal.meals.contains(where: { $0.meal.text == "Spiced wine" }) { try await Task.sleep(for: .milliseconds(20)) }
        let meal = try XCTUnwrap(journal.meals.last { $0.meal.text == "Spiced wine" })
        let entry = try XCTUnwrap(journal.entry(meal.id), "the entry shares the meal's id")
        XCTAssertEqual(entry.viceID, wine.id)
        XCTAssertEqual(journal.food(of: entry.id)?.item.name, "Spiced wine")
        // 40 g is 5 units, once: not the food's and the entry's.
        XCTAssertEqual((journal.alcoholUnits(on: journal.today) ?? 0) - units, 40 / FigureStrength.gramsPerUkUnit, accuracy: 0.05)
        XCTAssertEqual(journal.rimMarks(on: journal.today).count, marks, "its bead is on the dial already")
    }
}
