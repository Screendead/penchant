import XCTest

/// The walkthrough, paced for a viewer: a new email account, first run, the conversation and the Needs' "Not now", a
/// typed log with its receipts and one Undo, a mood on the wheel, an urge, Today, Settings › Reminders and back to the
/// conversation. Needs the Auth and Firestore emulators on their `firebase.json` ports.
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
            // The clip's Today needs all three; a tap during the page's push could miss.
            let row = app.buttons[name]
            see(row)
            let deadline = Date().addingTimeInterval(5)
            while !row.isSelected && Date() < deadline {
                if row.isHittable { row.tap() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            }
            XCTAssertTrue(row.isSelected, "\(name) was never picked\n\(app.debugDescription)")
        }
        pause()
        tap(app.buttons["Continue"])
        see(app.staticTexts["You\u{2019}re all set!"])
        tap(app.buttons["Start"])

        // The app opens on Today; the walk-through follows when a Need is due (a new email account has its email to
        // verify), within the launch rule's patience.
        let today = app.buttons["bar.today"]
        see(today)
        XCTAssertTrue(today.isSelected)
        let notNow = app.buttons["Not now"]
        if notNow.waitForExistence(timeout: 8) {
            pause(2 * readable)
            leave(notNow)
        }

        // The phone tier: one sentence, the coffees saved, the 7 picked on the wheel, and the mood taken back.
        tap(app.buttons["coach.open"])
        let input = app.textFields["coach.input"]
        tap(input)
        input.typeText("two coffees and a 7 for mood")
        pause()
        // Return sends (`onSubmit`) and puts the keyboard away; the keyboard's own key is also called "Send".
        input.typeText("\n")
        let coffeeUndo = app.buttons["coach.undo.Coffee"]
        let moodUndo = app.buttons["coach.undo.Mood"]
        see(coffeeUndo)
        dismissKeyboard()
        tap(app.buttons["Joy"])
        tap(app.buttons["Content"])
        tap(app.buttons["Pleased"])
        see(moodUndo)
        pause(2 * readable)
        moodUndo.tap()
        gone(moodUndo)
        XCTAssertTrue(coffeeUndo.exists)
        pause(2 * readable)
        tap(app.buttons["coach.close"])

        // A mood on the wheel: a family, a feeling, a word, then its strength.
        tap(app.buttons["Log"])
        see(app.staticTexts["What are you logging?"])
        tap(app.buttons["Mood"])
        see(app.staticTexts["How do you feel?"])
        tap(app.buttons["Joy"])
        tap(app.buttons["Happy"])
        tap(app.buttons["Delighted"])
        see(app.staticTexts["How strong?"])
        tap(app.buttons["4 of 5"])
        gone(app.staticTexts["How strong?"])
        pause()

        // An urge, from Something else.
        tap(app.buttons["Log"])
        see(app.staticTexts["What are you logging?"])
        tap(app.buttons["Something else"])
        tap(app.buttons["An urge"])
        see(app.staticTexts["Which habit?"])
        tap(app.buttons["Vape"])
        see(app.staticTexts["How strong is it?"])
        tap(app.buttons["Strong"])
        see(app.staticTexts["Did it pass?"])
        tap(app.buttons["Passed"])
        gone(app.staticTexts["Did it pass?"])

        // Today: the dial and the counts the sentence logged.
        let coffeeRow = app.buttons["today.row.Coffee"]
        see(coffeeRow)
        XCTAssertTrue(coffeeRow.label.hasPrefix("Coffee, 2"), coffeeRow.label)
        pause(3 * readable)

        // Settings › Reminders, then back to the conversation.
        tap(app.buttons["Settings"])
        see(app.staticTexts["Settings"])
        tap(app.buttons["Reminders"])
        see(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Turn off all reminders'")).firstMatch)
        pause(2 * readable)
        // A swipe in from the left edge goes back a page.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        gone(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Turn off all reminders'")).firstMatch)
        see(app.buttons["Reminders"])
        pause()
        tap(app.buttons["bar.today"])
        tap(app.buttons["coach.open"])
        see(input)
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
        if !element.waitForExistence(timeout: patience) {
            XCTFail("never appeared: \(element)\n\(app.debugDescription)", file: file, line: line)
        }
    }

    /// A flow head's way out, in the status bar's row. The run before this one tapped "Not now" at its accessibility
    /// frame's centre (y 26) and the walk-through never answered; each try is recorded, so the clip's result says
    /// which touch reached it.
    private func leave(_ button: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let tries: [(String, CGVector)] = [("centre", CGVector(dx: 0.5, dy: 0.5)), ("lower edge", CGVector(dx: 0.5, dy: 1.4))]
        for (name, offset) in tries {
            XCTContext.runActivity(named: "Not now: tap at its \(name), frame \(button.frame)") { _ in
                button.coordinate(withNormalizedOffset: offset).tap()
            }
            let deadline = Date().addingTimeInterval(3)
            while button.exists && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            if !button.exists {
                XCTContext.runActivity(named: "Not now answered the tap at its \(name)") { _ in }
                return
            }
        }
        XCTFail("Not now never answered\n\(app.debugDescription)", file: file, line: line)
    }

    /// Waits for the element to leave the screen.
    private func gone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(patience)
        while element.exists && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        XCTAssertFalse(element.exists, "never left: \(element)\n\(app.debugDescription)", file: file, line: line)
    }

    /// Drags the thread down so the keyboard steps aside and the receipts show whole.
    private func dismissKeyboard() {
        guard app.keyboards.firstMatch.exists else { return }
        let thread = app.scrollViews.firstMatch
        thread.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: thread.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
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
