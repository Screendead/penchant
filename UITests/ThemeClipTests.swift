import XCTest

/// Walks each theme through its launch, a press, a pushed page and back, a flow's pages, an entry saved, a change of
/// place and a change of theme, at a pace a recording can be read at. Record it with `xcrun simctl io <udid> recordVideo`.
@MainActor final class ThemeClipTests: XCTestCase {
    private let app = XCUIApplication()

    func testPaper() { walk("paper") }
    func testNeon() { walk("neon") }
    func testTerminal() { walk("terminal") }

    /// A tap ends the launch and touches nothing under it; a figure typed on a page that fits its window lets the
    /// keyboard go; a flow outside Log turns its pages and comes back.
    func testEdges() {
        continueAfterFailure = true
        app.launchEnvironment["PENCHANT_LATENCY_THEME"] = "neon"
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 20))
        let shown = Date()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.62)).tap()
        XCTAssertTrue(button("place.settings").waitForExistence(timeout: 20))
        print("EDGE ready \(Date().timeIntervalSince(shown))")
        XCTAssertFalse(button("Undo").exists, "the tap that ended the launch logged nothing")
        pause(1)

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log one'")).firstMatch.press(forDuration: 1)
        let figure = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'cup' AND value != ''")).firstMatch
        if figure.waitForExistence(timeout: 5) {
            figure.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
            app.textFields.firstMatch.typeText("2.5")
            pause(1)
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '2.5'")).firstMatch.exists, "the button says what was typed")
            let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
            top.press(forDuration: 0.02, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            pause(1)
            XCTAssertFalse(app.keyboards.firstMatch.exists, "a drag down puts the keyboard away")
            tap("Close")
        } else {
            XCTFail("no amount page")
        }

        tap("bar.history")
        tap("Share")
        tap("Next")
        let period = app.buttons.matching(NSPredicate(format: "label CONTAINS 'days' OR label CONTAINS 'month'")).allElementsBoundByIndex.first { $0.isHittable }
        period?.tap()
        pause(1.5)
        tap("Back")
        tap("Back")
        tap("Close")
    }

    /// The lens for a few seconds, for a recording.
    func testLens() {
        for theme in ["paper", "neon", "terminal"] {
            app.launchEnvironment = ["PENCHANT_LATENCY_THEME": theme, "PENCHANT_LATENCY_SCREEN": "lens"]
            app.launch()
            pause(8)
        }
    }

    private func walk(_ theme: String) {
        continueAfterFailure = true
        app.launchEnvironment["PENCHANT_LATENCY_THEME"] = theme
        app.launch()
        XCTAssertTrue(button("place.settings").waitForExistence(timeout: 30))
        pause(3)
        tap("place.settings")
        tap("Appearance")
        tap("Back")
        tap("Back")
        tap("Log")
        tap("Something else")
        tap("Back")
        tap("Coffee")
        if button("Close").exists { tap("Close") }
        let one = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log one'")).firstMatch
        if one.waitForExistence(timeout: 3) { one.tap() }
        pause(2.5)
        tap("bar.history")
        tap("bar.today")
        tap("place.settings")
        tap("Appearance")
        for other in ["Terminal", "Neon", "Paper"] where other.lowercased() != theme {
            tap(other)
            pause(3)
        }
    }

    private func button(_ name: String) -> XCUIElement {
        let all = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", name, name))
        return all.allElementsBoundByIndex.first { $0.isHittable } ?? all.firstMatch
    }

    private func tap(_ name: String) {
        guard button(name).waitForExistence(timeout: 6) else { return XCTFail("never appeared: \(name)") }
        button(name).tap()
        pause(1.2)
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
}
