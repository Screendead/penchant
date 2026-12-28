import Actions
import Engine
import Store
import XCTest

@testable import Penchant

final class LabelTextTests: XCTestCase {
    func testAWineLabelGivesItsStrengthAndBottle() {
        let f = LabelText.fields(["RIOJA", "Reserva", "13.5% vol", "75 cl"], name: "RIOJA Reserva")
        XCTAssertEqual(f.abv, 13.5)
        XCTAssertEqual(f.volumeMl, 750)
        XCTAssertEqual(f.name, "Rioja Reserva")
    }

    func testARaisedPointIsAPointAndTwoTightHeadingsAreTwo() {
        XCTAssertEqual(LabelText.fields(["Rioja 2023", "13•5% vol", "75cl"]).abv, 13.5)
        let tight = LabelText.fields(["Typical values Per 100gPer pack (400g)", "Energy 610kJ 2440kJ", "145kcal 580kcal", "Protein 8.1g 32.4g"])
        XCTAssertEqual(tight.per100["kcal"], 145)
        XCTAssertEqual(tight.perServing["kcal"], 580)
        XCTAssertEqual(tight.perServing["proteinG"], 32.4)
    }

    func testAPercentWithNoWordForAlcoholIsLeftOut() {
        XCTAssertNil(LabelText.fields(["100% recycled glass"]).abv)
        XCTAssertNil(LabelText.fields(["5% of your daily intake"]).abv)
    }

    func testABareStrengthBesideTheWordCounts() {
        XCTAssertEqual(LabelText.fields(["ABV", "4,8 %", "440ml"]).abv, 4.8)
    }

    func testTwoDifferentStrengthsGiveNone() {
        XCTAssertNil(LabelText.fields(["alc 5% vol", "alc 4% vol"]).abv)
    }

    func testCaffeinePerVolumeCountsOnlyAgainstTheOneContainer() {
        let can = LabelText.fields(["Energy drink", "250 ml", "Caffeine 32 mg/100 ml"])
        XCTAssertEqual(can.volumeMl, 250)
        XCTAssertEqual(can.caffeineMg, 80)
        XCTAssertNil(LabelText.fields(["Caffeine 32 mg/100 ml"]).caffeineMg)
    }

    func testCaffeineInTheTableIsInItsColumns() {
        let table = ["Comet Cola", "330 ml", "Nutrition per 100 ml", "Energy 180 kJ / 42 kcal", "Salt 0.02 g"]
        let can = LabelText.fields(table + ["Caffeine 10 mg"])
        XCTAssertEqual(can.per100["caffeineMg"], 10)
        XCTAssertEqual(can.caffeineMg, 33)
        XCTAssertEqual(can.food(name: "Comet Cola").figures.nutrients["caffeineMg"], 10)
        XCTAssertEqual(LabelText.fields(table + ["Caffeine", "10 mg"]).caffeineMg, 33)
        XCTAssertEqual(LabelText.fields(table + ["Caffeine 35 mg per can"]).caffeineMg, 35)
        XCTAssertEqual(LabelText.fields(table + ["Caffeine (10 mg/100 ml)"]).caffeineMg, 33)
        let two = LabelText.fields(["Nutrition per 100 ml per 250 ml serving", "Energy 22 kcal 55 kcal", "Caffeine 9.6 mg 24 mg", "500 ml"])
        XCTAssertEqual(two.per100["caffeineMg"], 9.6)
        XCTAssertEqual(two.perServing["caffeineMg"], 24)
        XCTAssertEqual(two.caffeineMg, 48)
    }

    func testAnMgFigureNeedsItsWord() {
        XCTAssertNil(LabelText.fields(["Sodium 40 mg"]).caffeineMg)
        XCTAssertEqual(LabelText.fields(["Nicotine", "20 mg"]).nicotineMg, 20)
    }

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

    func testTheCameraMovesOnOnlyWhenTwoReadingsAgree() {
        var steady = SteadyRead()
        XCTAssertNil(steady.take(LabelFields(volumeMl: 750)))
        XCTAssertNil(steady.take(LabelFields(volumeMl: 750)), "a volume alone is nothing to log")
        XCTAssertNil(steady.take(LabelFields(abv: 13)))
        XCTAssertNil(steady.take(LabelFields(abv: 13.5, volumeMl: 750, name: "Rioja")))
        let read = steady.take(LabelFields(abv: 13.5, name: "RIOJA"))
        XCTAssertEqual(read?.abv, 13.5)
        XCTAssertEqual(read?.volumeMl, 750)
        XCTAssertNil(steady.take(LabelFields(per100: ["kcal": 368, "fatG": 7.6])))
        XCTAssertNil(steady.take(LabelFields(per100: ["kcal": 368, "fatG": 7.6])), "part of a panel")
    }
}
