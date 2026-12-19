import XCTest

/// The walkthrough, paced for a viewer: a new email account, first run, the conversation and the Needs' "Not now", Today, a log and its Undo, the Log flow,
/// a habit's page and an earlier day. Needs the Auth and Firestore emulators on their `firebase.json` ports.
@MainActor final class WalkthroughTests: XCTestCase {
    private let app = XCUIApplication()
    private let readable: TimeInterval = 1.2
    private let patience: TimeInterval = 20

    func testWalkthrough() {
        continueAfterFailure = false
        let address = "clip-\(UUID().uuidString.prefix(8).lowercased())" + "@" + "example.com"
        let password = UUID().uuidString

        app.launch()
        tap(app.buttons["Use email instead"])

        let email = app.textFields["signin.email"]
        tap(email)
        email.typeText(address)
        dismissKeyboardTip()
        pause()
        tap(app.buttons["Continue"])

        let secret = app.secureTextFields["signin.password"]
        tap(secret)
        secret.typeText(password)
        pause()
        tap(app.buttons["Create an account"])
        dismissSavePassword()

        // A phone that held another sign-in's journal asks first; a clean one goes straight to first run.
        let track = app.staticTexts["What do you want to track?"]
        let ways = [app.buttons["Start a new journal"], app.buttons["Open a new journal"]]
        let deadline = Date().addingTimeInterval(patience)
        while !track.exists && Date() < deadline {
            if let way = ways.first(where: { $0.exists && $0.isHittable }) {
                pause()
                way.tap()
            }
            dismissSavePassword()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        see(track)
        tap(app.buttons["Continue"])

        see(app.staticTexts["Add your habits"])
        for name in ["Coffee", "Wine", "Vape"] {
            app.buttons[name].tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        pause()
        tap(app.buttons["Continue"])
        see(app.staticTexts["You\u{2019}re all set!"])
        tap(app.buttons["Start"])

        // From M2 the app opens in the conversation; the walk-through follows when a Need is due (a new email account
        // has its email to verify), within the launch rule's patience.
        let coach = app.buttons["bar.coach"]
        see(coach)
        XCTAssertTrue(coach.isSelected)
        let notNow = app.buttons["Not now"]
        if notNow.waitForExistence(timeout: 8) {
            pause()
            notNow.tap()
            see(coach)
        }
        tap(app.buttons["bar.today"])

        let coffeeRow = app.buttons["today.row.Coffee"]
        see(coffeeRow)
        tap(app.buttons["Log one Coffee"])
        let undo = app.buttons["Undo"]
        see(undo)
        XCTAssertTrue(coffeeRow.label.hasPrefix("Coffee, 1"), coffeeRow.label)
        tap(undo)
        see(app.buttons.matching(NSPredicate(format: "identifier == 'today.row.Coffee' AND label BEGINSWITH 'Coffee, 0'")).firstMatch)
        tap(app.buttons["Log one Coffee"])
        see(app.buttons["Undo"])

        tap(app.buttons["Log"])
        see(app.staticTexts["What are you logging?"])
        tap(app.buttons["Wine"])
        see(app.staticTexts["How much wine?"])
        tap(app.buttons["More"])
        let logTwo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log 2'")).firstMatch
        see(logTwo)
        tap(logTwo)
        see(app.staticTexts["What was going on?"])
        tap(app.buttons["With dinner"])

        let wineRow = app.buttons["today.row.Wine"]
        see(wineRow)
        XCTAssertTrue(wineRow.label.hasPrefix("Wine, 2"), wineRow.label)
        pause(2 * readable)
        tap(wineRow)
        see(app.staticTexts["Wine"])
        pause()
        tap(app.buttons["Back"])

        let date = app.buttons["today.date"]
        see(date)
        let todayWords = date.label
        tap(app.buttons["Day before"])
        see(app.buttons.matching(NSPredicate(format: "identifier == 'today.date' AND label != %@", todayWords)).firstMatch)
        pause()
        tap(app.buttons["bar.today"])
        see(app.buttons.matching(NSPredicate(format: "identifier == 'today.date' AND label == %@", todayWords)).firstMatch)
        pause(2 * readable)
    }

    // MARK: Steps

    /// Waits for the element, holds it on screen long enough to read, then taps it.
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        see(element, file: file, line: line)
        pause()
        element.tap()
    }

    private func see(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: patience), "never appeared: \(element)", file: file, line: line)
    }

    private func pause(_ seconds: TimeInterval? = nil) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds ?? readable))
    }

    /// The keyboard's first-use tip, in case the Simulator has not been told it was shown.
    private func dismissKeyboardTip() {
        let tip = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Speed up your typing'")).firstMatch
        guard tip.exists else { return }
        let continues = app.buttons.matching(identifier: "Continue")
        continues.element(boundBy: continues.count - 1).tap()
    }

    /// iOS may offer to save the new password; the clip is not about that.
    private func dismissSavePassword() {
        for owner in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let notNow = owner.buttons["Not Now"]
            if notNow.exists { notNow.tap() }
        }
    }
}
