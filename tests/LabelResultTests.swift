import Actions
import Engine
import Store
import XCTest

@testable import Penchant

final class LabelResultTests: XCTestCase {
    func testUnitsAreServingTimesStrength() {
        let r = LabelResult(fields: LabelFields(abv: 13.5, volumeMl: 750), servingMl: 175)
        XCTAssertEqual(r.strength(like: nil), StrengthInput(unit: "ukUnit", servingMl: 175, abv: 13.5))
        XCTAssertEqual(r.strength(like: nil)?.perServing ?? 0, 2.3625, accuracy: 0.0001)
    }

    /// What the page shows is what the journal counts: a 250 ml glass on a habit of 175 ml glasses is 250 ml.
    func testTheQuantityLoggedCarriesTheMillilitresShown() throws {
        let habit = HabitStrength(unit: .ukUnit, servingMl: 175, abv: 12)
        let read = LabelResult(fields: LabelFields(abv: 13.5), servingMl: 250)
        let quantity = read.quantity(2, of: habit)
        XCTAssertEqual(quantity * 175, 500, accuracy: 0.0001)
        let counted = try XCTUnwrap(FigureStrength(habit).perServing(abv: 13.5)) * quantity
        XCTAssertEqual(counted, 2 * (try XCTUnwrap(read.strength(like: nil)?.perServing)), accuracy: 0.0001)
        XCTAssertEqual(LabelResult(fields: LabelFields(abv: 13.5), servingMl: 175).quantity(1, of: habit), 1)
        XCTAssertEqual(read.quantity(2, of: nil), 2)
        XCTAssertEqual(LabelResult(fields: LabelFields(caffeineMg: 80), servingMl: 250).quantity(2, of: habit), 2)
    }

    /// "30 mg/100 ml" with the size out of sight is never the drink's own.
    func testAFigureFor100mlWaitsForTheSize() {
        let back = LabelFields(per100: ["caffeineMg": 30])
        XCTAssertTrue(back.unsized)
        XCTAssertNil(back.holding(nil).caffeineMg)
        XCTAssertEqual(back.holding(500).caffeineMg, 150)
        XCTAssertFalse(back.holding(500).unsized)
        XCTAssertEqual(LabelFields(volumeMl: 500, caffeineMg: 80, per100: ["caffeineMg": 30]).holding(nil).caffeineMg, 80, "printed for all of it")
    }

    func testADrinkIsLoggedAsTheFoodItIsAndKept() throws {
        var can = LabelFields(volumeMl: 500, name: "Howler Energy Zero")
        can.per100 = ["kcal": 3, "caffeineMg": 30]
        let two = try XCTUnwrap(LabelResult(fields: can.holding(nil)).item(2, countedAs: "c", nil))
        XCTAssertEqual(two.amount, 1000)
        XCTAssertEqual(two.nutrients, ["kcal": 30, "caffeineMg": 300])
        XCTAssertEqual(two.counts, [MealCountInput(habitId: "c", quantity: 2)])
        XCTAssertNil(LabelResult(fields: LabelFields(caffeineMg: 80)).item(1, countedAs: "c", nil), "no name")
        can.volumeMl = nil
        XCTAssertNil(LabelResult(fields: can).item(1, countedAs: "c", nil), "no size")

        let wine = LabelResult(fields: LabelFields(abv: 12.5, volumeMl: 750, name: "Rioja"), servingMl: 200)
        XCTAssertEqual(try XCTUnwrap(wine.item(1, countedAs: "c", nil)?.nutrients?["alcoholG"]), 19.7, accuracy: 0.05)
        let kept = wine.fields.food(name: "Rioja")
        XCTAssertEqual(kept.pack, 750)
        XCTAssertEqual(try XCTUnwrap(kept.figures.nutrients["alcoholG"]), 9.9, accuracy: 0.05)
    }
}
