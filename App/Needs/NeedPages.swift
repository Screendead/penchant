import Engine
import SwiftUI

// The Need pages this owner draws. Each ends by calling `done`; check-in and "Still there?" pages are their own
// owners' flows.

/// "Anything to add to yesterday?": a row per habit in `need.subjects`, and "Nothing" (`DayMarkClean`).
struct YesterdaysGapsPage: View {
    let need: Need
    let done: () -> Void

    var body: some View { Stub(name: "Yesterday", close: done) }
}

/// Changes the server refused, each with its words (`Catalogue.refusedWords`).
struct RefusedChangesPage: View {
    let need: Need
    let done: () -> Void

    var body: some View { Stub(name: "Changes not saved", close: done) }
}

struct LogFirstOnePage: View {
    let need: Need
    let done: () -> Void

    var body: some View { Stub(name: "Log your first one", close: done) }
}

/// "Send the link again" (`app.sendVerificationEmail()`), and a check when the app returns
/// (`app.checkEmailVerified()`).
struct VerifyEmailPage: View {
    let need: Need
    let done: () -> Void

    var body: some View { Stub(name: "Verify your email", close: done) }
}

struct SaveRecoveryKeyPage: View {
    let need: Need
    let done: () -> Void

    var body: some View { Stub(name: "Save your recovery key", close: done) }
}
