import XCTest

/// The M3 clip: a verified email account signs in, first run picks Wine and makes Beer, two months of drinks are
/// seeded through the app (`PENCHANT_WALK=history`), and the coach is asked "am I drinking more than last month?";
/// consent is given on its card and the reply's chart and read line are held on screen. Needs the Auth, Firestore
/// and Functions emulators on their `firebase.json` ports (`tools/record-clip.sh <out> coach`).
@MainActor final class CoachClipTests: XCTestCase {
    private let app = XCUIApplication()
    private let readable: TimeInterval = 1.2
    private let patience: TimeInterval = 20

    func testCoachAnswersWithChart() throws {
        continueAfterFailure = false
        let address = "m3-\(UUID().uuidString.prefix(8).lowercased())" + "@" + "example.com"
        let password = UUID().uuidString
        // Claude refuses an unverified email; an account made verified before its first sign-in carries that in
        // its first token.
        try verifiedAccount(address, password)

        app.launchEnvironment["PENCHANT_WALK"] = "history"
        app.launch()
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

        let track = app.staticTexts["What do you want to track?"]
        let ways = [app.buttons["Start a new journal"], app.buttons["Open a new journal"]]
        let deadline = Date().addingTimeInterval(patience)
        while !track.exists && Date() < deadline {
            if let way = ways.first(where: { $0.exists && $0.isHittable }) { way.tap() }
            dismissSavePassword()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        see(track)
        tap(app.buttons["Continue"])

        see(app.staticTexts["Add your habits"])
        let wine = app.buttons["Wine"]
        see(wine)
        let picked = Date().addingTimeInterval(5)
        while !wine.isSelected && Date() < picked {
            if wine.isHittable { wine.tap() }
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        XCTAssertTrue(wine.isSelected, "Wine was never picked\n\(app.debugDescription)")
        tap(app.buttons["Something else"])
        see(app.staticTexts["What's it called?"])
        let name = app.textFields.firstMatch
        tap(name)
        name.typeText("Beer")
        tap(app.buttons["Next"])
        tap(app.buttons["Drinks"])
        tap(app.buttons["Add Beer"])
        see(app.staticTexts["Add your habits"])
        tap(app.buttons["Continue"])
        see(app.staticTexts["You\u{2019}re all set!"])
        tap(app.buttons["Start"])

        see(app.buttons["bar.today"])
        let notNow = app.buttons["Not now"]
        if notNow.waitForExistence(timeout: 5) { notNow.tap() }
        // The walk logs the two months once first run is over; give its writes time to land.
        pause(8)

        tap(app.buttons["coach.open"])
        let input = app.textFields["coach.input"]
        tap(input)
        input.typeText("am I drinking more than last month?")
        pause()
        input.typeText("\n")

        // The consent card, then the page; Enable sends the question again on its own.
        tap(app.buttons["Turn on"], within: 60)
        tap(app.buttons["Enable"])

        let chart = app.descendants(matching: .any)["coach.chart"]
        let read = app.buttons["coach.read"]
        see(chart, within: 120)
        see(read, within: 30)
        pause(3)
        // The reply's words, for whoever reads the result bundle.
        let words = XCTAttachment(string: app.debugDescription)
        words.name = "reply"
        words.lifetime = .keepAlways
        add(words)
    }

    // MARK: Steps

    private func tap(_ element: XCUIElement, within: TimeInterval? = nil, file: StaticString = #filePath, line: UInt = #line) {
        see(element, within: within, file: file, line: line)
        pause()
        element.tap()
    }

    private func see(_ element: XCUIElement, within: TimeInterval? = nil, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: within ?? patience) {
            XCTFail("never appeared: \(element)\n\(app.debugDescription)", file: file, line: line)
        }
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
