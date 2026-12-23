import XCTest

/// Taps through Settings, a Log flow and the bar on the preview journal in each theme, at a reading pace, so the
/// app's latency probe can time every tap. Run with `tools/latency.sh`, which prints the probe's numbers; the test
/// itself asserts only that each screen arrives.
@MainActor final class LatencyTests: XCTestCase {
    private let app = XCUIApplication()
    private let rounds = 5

    func testPaper() { walk("paper") }
    func testNeon() { walk("neon") }
    func testTerminal() { walk("terminal") }

    private func walk(_ theme: String) {
        continueAfterFailure = false
        app.launchEnvironment["PENCHANT_LATENCY_THEME"] = theme
        app.launch()
        XCTAssertTrue(button("place.settings").waitForExistence(timeout: 30), app.debugDescription)
        settle(2)
        for _ in 0..<rounds {
            tap("place.settings", then: "What you track")
            for row in ["What you track", "Reminders", "Appearance"] {
                tap(row, then: "Back")
                tap("Back", then: row)
            }
            tap("Back", then: "place.settings")
            tap("Log", then: "Coffee, amount and time")
            tap("Coffee, amount and time", then: "Close")
            tap("Close", then: "place.settings")
            tap("Log", then: "Something else")
            tap("Something else", then: "Back")
            tap("Back", then: "Something else")
            tap("Close", then: "place.settings")
            tap("bar.history", then: "bar.today")
            tap("bar.today", then: "place.settings")
        }
    }

    private func button(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", name, name)).firstMatch
    }

    /// Taps the hittable button called `name` (a page under the one shown can keep its own Back in the tree) and
    /// waits for `next`.
    private func tap(_ name: String, then next: String) {
        XCTAssertTrue(button(name).waitForExistence(timeout: 10), "never appeared: \(name)\n\(app.debugDescription)")
        let matches = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", name, name))
        let target = matches.allElementsBoundByIndex.first { $0.isHittable } ?? matches.firstMatch
        target.tap()
        XCTAssertTrue(button(next).waitForExistence(timeout: 10), "never appeared: \(next)\n\(app.debugDescription)")
        settle(1)
    }

    private func settle(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
}
