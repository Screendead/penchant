import Actions
import XCTest

@testable import Penchant

final class LabelTextTests: XCTestCase {
    func testAWineLabelGivesItsStrengthAndBottle() {
        let f = LabelText.fields(["RIOJA", "Reserva", "13.5% vol", "75 cl"], name: "RIOJA Reserva")
        XCTAssertEqual(f.abv, 13.5)
        XCTAssertEqual(f.volumeMl, 750)
        XCTAssertEqual(f.name, "Rioja Reserva")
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

    func testAnMgFigureNeedsItsWord() {
        XCTAssertNil(LabelText.fields(["Sodium 40 mg"]).caffeineMg)
        XCTAssertEqual(LabelText.fields(["Nicotine", "20 mg"]).nicotineMg, 20)
    }

    func testUnitsAreServingTimesStrength() {
        let r = LabelResult(fields: LabelFields(abv: 13.5, volumeMl: 750), servingMl: 175)
        XCTAssertEqual(r.units ?? 0, 2.3625, accuracy: 0.0001)
        XCTAssertEqual(r.strength, StrengthInput(unit: "ukUnit", servingMl: 175, abv: 13.5))
    }
}
