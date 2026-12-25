import Actions
import Store
import XCTest

@testable import Penchant

@MainActor final class StrengthTests: XCTestCase {
    private func habit(_ name: String, _ journal: JournalModel) throws -> Habit {
        try XCTUnwrap(journal.habits.first { $0.name == name })
    }

    private func save(_ strength: StrengthInput, on name: String, _ journal: JournalModel) async throws {
        var input = HabitEdit.Input(habitId: try habit(name, journal).id)
        input.strength = .set(strength)
        let receipt = await journal.run(HabitEdit.self, input, confirmed: true)
        XCTAssertEqual(receipt?.outcome, .applied)
        let wanted = strength.servingMl ?? strength.caffeineMg
        for _ in 0..<300 {
            let now = try habit(name, journal).strength
            if (now?.servingMl ?? now?.caffeineMg) == wanted, now?.abv == strength.abv { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("not stored")
    }

    /// A habit the older app counts in grams or in its own standard drink keeps both, set by hand or from a label.
    func testADrinkKeepsTheUnitItIsCountedIn() async throws {
        let journal = await PreviewJournal.model()
        for (unit, grams) in [("grams", nil), ("standardDrink", 14)] as [(String, Double?)] {
            try await save(StrengthInput(unit: unit, servingMl: 175, abv: 12, drinkGrams: grams), on: "Wine", journal)
            let wine = try habit("Wine", journal)

            try await save(.drink(abv: 14.5, servingMl: 200, like: journal.drinkCount(for: wine.id)), on: "Wine", journal)
            let kept = StrengthUnit(rawValue: unit)
            XCTAssertEqual(
                try habit("Wine", journal).strength,
                HabitStrength(unit: try XCTUnwrap(kept), servingMl: 200, abv: 14.5, drinkGrams: grams))

            let label = LabelResult(fields: LabelFields(abv: 13), servingMl: 250)
            try await save(try XCTUnwrap(label.strength(like: journal.drinkCount(for: wine.id))), on: "Wine", journal)
            XCTAssertEqual(
                try habit("Wine", journal).strength,
                HabitStrength(unit: try XCTUnwrap(kept), servingMl: 250, abv: 13, drinkGrams: grams))

            // The person's other drinks are counted the same way, a new one too.
            let coffee = try habit("Coffee", journal)
            for id in [coffee.id, nil] {
                XCTAssertEqual(
                    StrengthInput.drink(abv: 5, servingMl: 330, like: journal.drinkCount(for: id)),
                    StrengthInput(unit: unit, servingMl: 330, abv: 5, drinkGrams: grams))
            }
        }
    }

    func testCaffeineIsStoredInMilligramsAndLeavesADrinkInUnits() async throws {
        let journal = await PreviewJournal.model()
        try await save(StrengthInput(unit: "mg", caffeineMg: 95), on: "Coffee", journal)
        let coffee = try habit("Coffee", journal)
        XCTAssertEqual(coffee.strength, HabitStrength(unit: .mg, caffeineMg: 95))
        XCTAssertEqual(
            StrengthInput.drink(abv: 5, servingMl: 330, like: journal.drinkCount(for: coffee.id)),
            StrengthInput(unit: "ukUnit", servingMl: 330, abv: 5))
    }
}
