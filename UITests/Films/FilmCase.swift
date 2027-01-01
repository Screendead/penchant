import XCTest

/// A film of the app: the changed thing, used from a cold start. A PR that changes what Jack sees adds or updates one
/// here, `<What>Film.swift` holding `final class <What>Film: FilmCase` with `testFilm`. The Mac films the ones a merge
/// touched, or `StandardFilm` when it touched none, before the build goes on his iPhone; one that fails stops the build.
///
/// `tools/record-clip.sh <out.mp4> LabelFilm` films one. It needs the Auth and Firestore emulators only: nothing in a
/// film may wait on Claude. The journal is made up: Coffee and Wine, two saved foods, a training plan with a session today.
@MainActor class FilmCase: XCTestCase {
    let app = XCUIApplication()
    private let readable: TimeInterval = 0.6
    private let patience: TimeInterval = 15

    /// Makes the journal, closes the app and opens it cold; `used` is what the film shows.
    func film(_ used: () -> Void) {
        continueAfterFailure = false
        app.launchEnvironment["PENCHANT_WALK"] = "switchday"
        app.launch()
        signUp()
        firstRun()
        // Saved foods and the plan land after first run, and a page still being written would open half made.
        see(app.buttons["bar.today"])
        pause(6)
        app.terminate()
        app.launchEnvironment = [:]
        // `tools/record-clip.sh` cuts the clip to here by this name.
        XCTContext.runActivity(named: "Film starts") { _ in app.launch() }
        see(app.buttons["bar.today"])
        dismissWalkThrough()
        pause(2)
        used()
        pause(2)
        XCTContext.runActivity(named: "Film ends") { _ in }
    }

    // MARK: Steps

    /// Waits for the element, holds long enough to read, taps it, and lets what it opens settle.
    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        see(element, file: file, line: line)
        pause()
        element.tap()
    }

    func tap(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(app.buttons[name].firstMatch, file: file, line: line)
    }

    func see(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: patience) { XCTFail("never appeared: \(name(element))", file: file, line: line) }
    }

    func see(_ words: String, file: StaticString = #filePath, line: UInt = #line) {
        see(app.staticTexts[words].firstMatch, file: file, line: line)
    }

    func gone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForNonExistence(timeout: patience) { XCTFail("never left: \(name(element))", file: file, line: line) }
    }

    /// The app asks how he feels after about one tapped log in three, drawn at random, on a page over everything else.
    func leaveFeelings() {
        let question = app.staticTexts["How do you feel?"]
        guard question.waitForExistence(timeout: 2) else { return }
        tap("Close")
        gone(question)
    }

    func pause(_ times: Double = 1) { RunLoop.current.run(until: Date().addingTimeInterval(times * readable)) }

    /// `"Log" Button` as XCTest writes an element, which is what Jack is told when a film stops a build.
    private func name(_ element: XCUIElement) -> String { "\(element)" }

    // MARK: Before the film

    private func signUp() {
        quick(app.buttons["Use email instead"])
        let email = app.textFields["signin.email"]
        quick(email)
        email.typeText("film-\(UUID().uuidString.prefix(8).lowercased())" + "@" + "example.com")
        quick(app.buttons["Continue"])
        let secret = app.secureTextFields["signin.password"]
        quick(secret)
        secret.typeText(UUID().uuidString)
        quick(app.buttons["Create an account"])
    }

    private func firstRun() {
        see("What do you want to track?")
        notNowToPasswords()
        quick(app.buttons["Continue"])
        see("Add your habits")
        for habit in ["Coffee", "Wine"] {
            let row = app.buttons[habit]
            let deadline = Date().addingTimeInterval(8)
            // A tap during the page's push misses.
            while !row.isSelected && Date() < deadline {
                if row.isHittable { row.tap() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            }
        }
        quick(app.buttons["Continue"])
        quick(app.buttons["Start"])
    }

    private func quick(_ element: XCUIElement) {
        see(element)
        element.tap()
    }

    /// iOS may offer to save the new password.
    private func notNowToPasswords() {
        for owner in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let notNow = owner.buttons["Not Now"]
            if notNow.waitForExistence(timeout: 1) { notNow.tap() }
        }
    }

    /// A Need due at launch opens over Today; its way out is part of what a cold start shows.
    private func dismissWalkThrough() {
        let notNow = app.buttons["Not now"]
        guard notNow.waitForExistence(timeout: 4) else { return }
        pause()
        notNow.tap()
        gone(notNow)
    }
}
