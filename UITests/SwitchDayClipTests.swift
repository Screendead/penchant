import XCTest

/// The switch-day clip: a day in the switch build, paced for a viewer. A verified email account signs in and first
/// run picks Coffee and Wine; `PENCHANT_WALK=switchday` saves Egg and Toast and a week-1 plan with a session today.
/// Then Today's +1 and its Undo bar, a typed meal through Log reaching Today's protein line and the Food place, the plan
/// page and today's session played through with its feedback, Progress, one coach question, and Settings › What you
/// track. Needs the Auth, Firestore and Functions emulators on their `firebase.json` ports
/// (`tools/record-clip.sh <out> day`).
@MainActor final class SwitchDayClipTests: XCTestCase {
    private let app = XCUIApplication()
    private let readable: TimeInterval = 1.6
    private let patience: TimeInterval = 20

    func testSwitchDay() throws {
        continueAfterFailure = false
        let address = "day-\(UUID().uuidString.prefix(8).lowercased())" + "@" + "example.com"
        let password = UUID().uuidString
        // Claude refuses an unverified email; an account made verified before its first sign-in carries that in its
        // first token.
        try verifiedAccount(address, password)

        app.launchEnvironment["PENCHANT_WALK"] = "switchday"
        app.launch()
        signIn(address, password)
        firstRun()

        see(app.buttons["bar.today"])
        dismissWalkThrough()

        // 1. Today: the habits, one Coffee with +1, the Undo bar.
        tap(app.buttons["bar.today"])
        let coffee = app.buttons["today.row.Coffee"]
        see(coffee)
        pause(2 * readable)
        tap(app.buttons["Log one Coffee"])
        see(app.buttons["Undo"])
        XCTAssertTrue(coffee.label.hasPrefix("Coffee, 1"), coffee.label)
        pause(2 * readable)

        // 2. A meal through Log, its protein on Today, then the Food place.
        tap(app.buttons["Log"])
        see(app.staticTexts["What are you logging?"])
        tap(app.buttons["Something else"])
        tap(app.buttons["A meal"])
        see(app.staticTexts["What did you eat?"])
        let meal = app.textFields.firstMatch
        tap(meal)
        meal.typeText("two eggs and toast")
        pause()
        tap(app.buttons["Next"])
        see(app.staticTexts["Save this meal?"])
        pause(2 * readable)
        tap(app.buttons["Save"])
        gone(app.staticTexts["Save this meal?"])
        let protein = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Protein: '")).firstMatch
        see(protein)
        app.swipeUp()
        pause(3 * readable)
        XCTAssertFalse(protein.label.contains("Not known"), protein.label)
        app.swipeDown()
        tap(app.buttons["bar.food"])
        see(app.buttons["Log a meal"])
        pause(3 * readable)

        // 3. Training: the plan page, today's session, the player, feedback.
        tap(app.buttons["bar.training"])
        tap(row("This week"))
        let today = app.descendants(matching: .any)["plan.today"]
        see(today)
        pause(2 * readable)
        tap(today)
        let start = app.buttons["Start"]
        see(start)
        pause(2 * readable)
        start.tap()
        declineHealth()
        see(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Step 1 of'")).firstMatch)
        pause(2 * readable)
        play()
        tap(app.buttons["Save"])
        see(app.staticTexts["How was it?"])
        tap(app.buttons["Good"])
        gone(app.staticTexts["How was it?"])
        pause(readable)

        // 4. Progress, with the medal the session earned.
        app.swipeDown()
        let progress = row("Progress")
        if !progress.exists { tap(app.buttons["bar.training"]) }
        tap(progress)
        see(app.staticTexts["Progress"])
        pause(2 * readable)
        app.swipeUp()
        pause(3 * readable)

        // 5. Coach: one food question, answered live when the emulator has a key. A failed reply is recorded and the
        // clip goes on to Settings; the test fails at the end.
        tap(app.buttons["bar.training"])
        tap(app.buttons["coach.open"])
        let replied = ask("how much protein have I had today?")
        tap(app.buttons["coach.close"])

        // 6. Settings › What you track, with the Food switch.
        tap(app.buttons["bar.today"])
        app.swipeDown()
        tap(app.buttons["Settings"])
        tap(row("What you track"))
        see(app.switches["Food"])
        pause(3 * readable)

        let words = XCTAttachment(string: app.debugDescription)
        words.name = "end"
        words.lifetime = .keepAlways
        add(words)
        XCTAssertTrue(replied, "the coach never finished a reply")
    }

    // MARK: Scenes

    private func signIn(_ address: String, _ password: String) {
        tap(app.buttons["Use email instead"])
        let email = app.textFields["signin.email"]
        tap(email)
        email.typeText(address)
        dismissKeyboardTip()
        tap(app.buttons["Continue"])
        let secret = app.secureTextFields["signin.password"]
        tap(secret)
        secret.typeText(password)
        tap(app.buttons["Sign in"])
        dismissSavePassword()
    }

    private func firstRun() {
        let track = app.staticTexts["What do you want to track?"]
        let ways = [app.buttons["Start a new journal"], app.buttons["Open a new journal"]]
        let deadline = Date().addingTimeInterval(patience)
        while !track.exists && Date() < deadline {
            if let way = ways.first(where: { $0.exists && $0.isHittable }) { way.tap() }
            dismissSavePassword()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        see(track)
        pause()
        tap(app.buttons["Continue"])
        see(app.staticTexts["Add your habits"])
        for name in ["Coffee", "Wine"] {
            let row = app.buttons[name]
            see(row)
            let picked = Date().addingTimeInterval(5)
            while !row.isSelected && Date() < picked {
                if row.isHittable { row.tap() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            }
            XCTAssertTrue(row.isSelected, "\(name) was never picked\n\(app.debugDescription)")
        }
        tap(app.buttons["Continue"])
        see(app.staticTexts["You\u{2019}re all set!"])
        tap(app.buttons["Start"])
    }

    /// The walk-through a new account may open with; its way out sits in the status bar's row.
    private func dismissWalkThrough() {
        let notNow = app.buttons["Not now"]
        guard notNow.waitForExistence(timeout: 8) else { return }
        pause()
        for offset in [CGVector(dx: 0.5, dy: 0.5), CGVector(dx: 0.5, dy: 1.4)] {
            notNow.coordinate(withNormalizedOffset: offset).tap()
            let deadline = Date().addingTimeInterval(3)
            while notNow.exists && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            if !notNow.exists { return }
        }
    }

    /// Steps through the session: Done where a step waits for it, else Next; the first steps held long enough to read.
    private func play() {
        let save = app.buttons["Save"]
        for n in 0..<30 where !save.exists {
            dismissAlerts()
            let done = app.buttons["Done"]
            let next = app.buttons["Next"]
            if done.exists && done.isHittable {
                done.tap()
            } else if next.exists && next.isEnabled {
                next.tap()
            } else {
                dismissAlerts()
            }
            pause(n < 2 ? 2 * readable : 0.8)
        }
        see(save)
        pause(2 * readable)
    }

    /// Sends a question, answers the coach's consent if it asks, and waits for the reply to finish.
    private func ask(_ question: String) -> Bool {
        let input = app.textFields["coach.input"]
        tap(input)
        input.typeText(question)
        pause()
        input.typeText("\n")
        let stop = app.buttons["coach.stop"]
        var working = false
        let deadline = Date().addingTimeInterval(150)
        while Date() < deadline {
            for consent in ["Turn on", "Enable"] where app.buttons[consent].exists && app.buttons[consent].isHittable {
                pause()
                app.buttons[consent].tap()
            }
            if stop.exists { working = true } else if working { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        pause(4 * readable)
        let reply = XCTAttachment(string: app.debugDescription)
        reply.name = "reply"
        reply.lifetime = .keepAlways
        add(reply)
        let refused = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "can\u{2019}t be sent")).firstMatch
        return working && !stop.exists && !refused.exists
    }

    // MARK: Steps

    /// A link row, whose label runs on into its value.
    private func row(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", title, "\(title),")).firstMatch
    }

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

    private func gone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(patience)
        while element.exists && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        XCTAssertFalse(element.exists, "never left: \(element)\n\(app.debugDescription)", file: file, line: line)
    }

    private func pause(_ seconds: TimeInterval? = nil) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds ?? readable))
    }

    private func dismissKeyboardTip() {
        let tip = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Speed up your typing'")).firstMatch
        guard tip.exists else { return }
        let continues = app.buttons.matching(identifier: "Continue")
        continues.element(boundBy: continues.count - 1).tap()
    }

    private func dismissSavePassword() {
        for owner in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let notNow = owner.buttons["Not Now"]
            if notNow.exists { notNow.tap() }
        }
    }

    /// A permission the player may ask for (Health's sheet, notifications); the clip declines it. Health's sheet is
    /// served into the app by another process, so each owner is asked.
    private func dismissAlerts() {
        let owners = [
            app, XCUIApplication(bundleIdentifier: "com.apple.springboard"),
            XCUIApplication(bundleIdentifier: "com.apple.HealthPrivacyService"),
        ]
        for owner in owners {
            for word in ["Don\u{2019}t Allow", "Don't Allow"] {
                let button = owner.buttons[word]
                if button.exists && button.isHittable {
                    pause()
                    button.tap()
                    return
                }
            }
        }
    }

    /// Gives Health's sheet a moment to arrive after Start, and declines it.
    private func declineHealth() {
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            dismissAlerts()
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        if app.staticTexts["Health Access"].exists, let first = app.navigationBars.buttons.allElementsBoundByIndex.first {
            first.tap()
        }
        let sheet = XCTAttachment(string: app.debugDescription)
        sheet.name = "after start"
        sheet.lifetime = .keepAlways
        add(sheet)
    }

    // MARK: Auth emulator

    /// Signs up through the Auth emulator's REST API, then marks the email verified with its `owner` admin token.
    /// The emulator only: `demo-tracker` on 127.0.0.1:9099.
    private func verifiedAccount(_ email: String, _ password: String) throws {
        let base = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1"
        let made = try post("\(base)/accounts:signUp?key=demo", ["email": email, "password": password], owner: false)
        let uid = try XCTUnwrap(made["localId"] as? String, "sign-up returned no localId")
        _ = try post("\(base)/projects/demo-tracker/accounts:update", ["localId": uid, "emailVerified": true], owner: true)
    }

    private func post(_ url: String, _ body: [String: Any], owner: Bool) throws -> [String: Any] {
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if owner { request.setValue("Bearer owner", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let done = expectation(description: url)
        nonisolated(unsafe) var result: (Data?, Int) = (nil, 0)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            result = (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 15)
        XCTAssertEqual(result.1, 200, String(decoding: result.0 ?? Data(), as: UTF8.self))
        return (try? JSONSerialization.jsonObject(with: result.0 ?? Data())) as? [String: Any] ?? [:]
    }
}
