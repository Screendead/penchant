import XCTest

@testable import Penchant

final class FoodMatcherTests: XCTestCase {
    func known(_ name: String, protein: Double) -> FoodMatcher.Known {
        FoodMatcher.Known(name: name, unit: "g", amount: 50, nutrients: ["protein": protein], saved: true)
    }

    func testOnJoinsTwoFoods() {
        let m = FoodMatcher(known: [known("Egg", protein: 6), known("Toast", protein: 3)])
        let (items, unmatched) = m.match("two eggs on toast")
        XCTAssertEqual(unmatched, [])
        XCTAssertEqual(items.map(\.name), ["Egg", "Toast"])
        XCTAssertEqual(items.map { $0.nutrients?["protein"] }, [12, 3])
    }

    func testAKnownNameWithOnStaysWhole() {
        let m = FoodMatcher(known: [
            known("Beans on toast", protein: 10), known("Toast", protein: 3), known("Chicken on the bone", protein: 25),
            known("Rice", protein: 2),
        ])
        XCTAssertEqual(m.match("beans on toast").0.map(\.name), ["Beans on toast"])
        XCTAssertEqual(m.match("chicken on the bone on rice").0.map(\.name), ["Chicken on the bone", "Rice"])
    }

    func testAnUnknownSideIsNotMatched() {
        let m = FoodMatcher(known: [known("Egg", protein: 6)])
        let (items, unmatched) = m.match("two eggs on sourdough")
        XCTAssertEqual(items.map(\.name), ["Egg"])
        XCTAssertEqual(unmatched, ["sourdough"])
    }
}
