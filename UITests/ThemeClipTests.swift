import XCTest

/// Walks each theme through its launch, a press, a pushed page and back, a flow's pages, an entry saved, a change of
/// place and a change of theme, at a pace a recording can be read at. Record it with `xcrun simctl io <udid> recordVideo`.
@MainActor final class ThemeClipTests: XCTestCase {
    private let app = XCUIApplication()

    func testPaper() { walk("paper") }
    func testNeon() { walk("neon") }
    func testTerminal() { walk("terminal") }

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
