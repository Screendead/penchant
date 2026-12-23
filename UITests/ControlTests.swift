import XCTest

/// Drags, flings and types on the shared controls as a finger does, on the bench (`App/Themes/ControlRenders.swift`).
@MainActor final class ControlTests: XCTestCase {
    private let app = XCUIApplication()

    func testPaper() { use("paper") }
    func testNeon() { use("neon") }
    func testTerminal() { use("terminal") }

    private func use(_ theme: String) {
        continueAfterFailure = true
        app.launchEnvironment["PENCHANT_LATENCY_THEME"] = theme
        app.launchEnvironment["PENCHANT_LATENCY_SCREEN"] = "controls"
        app.launch()
        let cups = figure("cups"), kilos = figure("kg")
        XCTAssertTrue(cups.waitForExistence(timeout: 30))
        pause(1)

        drag(from: cups, below: 105, by: 60, speed: 80)
        XCTAssertGreaterThan(number(cups), 2, "a slow drag right is more")
        let slow = number(cups)
        XCTAssertEqual((slow * 2).rounded(), slow * 2, "stops on a step")
        drag(from: cups, below: 105, by: -90, speed: 120)
        XCTAssertLessThan(number(cups), slow)

        drag(from: kilos, below: 105, by: 110, speed: 1400, hold: 0)
        pause(1)
        print("CONTROL fling \(number(kilos))")
        XCTAssertGreaterThan(number(kilos), 84, "a fling runs on")

        kilos.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        pause(1)
        field.typeText("79.6")
        pause(1)
        let above = field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -30))
        above.press(forDuration: 0.02, thenDragTo: above.withOffset(CGVector(dx: 0, dy: 500)))
        pause(1)
        XCTAssertEqual(number(kilos), 79.6)

        let was = cups.frame.midY
        let line = kilos.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 20, dy: 105))
        line.press(forDuration: 0.02, thenDragTo: line.withOffset(CGVector(dx: 0, dy: -300)), withVelocity: 500, thenHoldForDuration: 0.2)
        XCTAssertLessThan(cups.frame.midY, was - 100, "the page scrolls from the line")
        XCTAssertEqual(number(kilos), 79.6, "and the line stays")

        let time = app.descendants(matching: .any)["Time"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        while time.frame.maxY > app.frame.height - 150 { nudge(-120) }
        let r = time.frame.width * 124 / 320
        turn(time, r, from: 480, through: [440, 390, 330, 250])
        print("CONTROL turned back \(time.value ?? "")")
        turn(time, r, from: minute(time), through: [340, 420, 500, 560, 640, 760, 900])
        XCTAssertEqual(time.value as? String, "09:12", "stops at now")
        time.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        app.textFields.firstMatch.typeText("0730")
        pause(1)
        XCTAssertEqual(time.value as? String, "07:30")
        app.buttons["Now"].firstMatch.tap()
        pause(1)
        XCTAssertEqual(time.value as? String, "09:12")
        pause(1)
    }

    private func figure(_ unit: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value != nil AND value != ''", unit)).firstMatch
    }
    private func number(_ e: XCUIElement) -> Double { Double(e.value as? String ?? "") ?? .nan }
    private func minute(_ e: XCUIElement) -> Double {
        let parts = (e.value as? String ?? "0:0").split(separator: ":").compactMap { Double($0) }
        return parts[0] * 60 + parts[1]
    }

    private func drag(from e: XCUIElement, below: CGFloat, by dx: CGFloat, speed: CGFloat, hold: TimeInterval = 0.3) {
        let start = e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: below))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: .init(rawValue: speed),
            thenHoldForDuration: hold)
        pause(0.6)
    }

    private func nudge(_ dy: CGFloat) {
        let side = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.6))
        side.press(forDuration: 0.02, thenDragTo: side.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: 300, thenHoldForDuration: 0.3)
    }

    /// Round the rim in straight runs, each its own touch: XCTest drags only from point to point.
    private func turn(_ dial: XCUIElement, _ r: CGFloat, from: Double, through: [Double]) {
        func at(_ m: Double) -> XCUICoordinate {
            let a = m / 1440 * 2 * .pi - .pi / 2
            return dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: r * cos(a), dy: r * sin(a)))
        }
        var last = from
        for m in through {
            at(last).press(forDuration: 0.02, thenDragTo: at(m), withVelocity: 160, thenHoldForDuration: 0.05)
            last = min(m, 552)
        }
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
}
