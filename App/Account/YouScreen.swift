import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Settings › You, the account page: who is signed in, Units, App lock, Sign out and Delete account. Sign out asks
/// first when changes have not reached the server.
struct YouSettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var unsynced: Int?
    @State private var busy = false
    @State private var problem: String?
    @State private var choosingUnits = false
    @State private var details: AccountDetails?

    init(unsynced: Int? = nil) { _unsynced = State(initialValue: unsynced) }

    var body: some View {
        Group {
            if let unsynced {
                question(unsynced)
            } else if choosingUnits {
                units
            } else {
                page
            }
        }
        .changes(on: unsynced)
        .changes(on: choosingUnits)
    }

    private var page: some View {
        SettingsPage(title: "You") {
            VStack(spacing: 0) {
                if let details {
                    LinkRow("Email", value: details.email ?? "None") { navigator.start(.changeEmail) }
                    LinkRow("Verified", value: details.emailVerified ? "Yes" : "No", chevron: false) {}.disabled(true)
                    LinkRow("Sign in with Apple", value: details.hasApple ? "Linked" : "Not linked", chevron: false) {}
                        .disabled(true)
                }
                LinkRow("Units", value: settings.units == .pounds ? "Pounds" : "Kilograms") { choosingUnits = true }
                LinkRow(AppLockWords.row, value: app.appLock.on ? "On" : "Off") { navigator.open(.settingsAppLock) }
                LinkRow("Sign out", chevron: false) { signOut(discarding: false) }
                    .disabled(busy)
                LinkRow("Delete account", ink: .danger) { navigator.start(.deleteAccount) }
            }
            .padding(.top, Space.xxl)
            ProblemLine(text: problem)
        }
        .task { details = await app.account?.details() }
    }

    private var units: some View {
        FlowPage("Units", back: { choosingUnits = false }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([MassUnits.kilograms, .pounds], id: \.self) { unit in
                    ChoiceRow(unit == .pounds ? "Pounds" : "Kilograms", selected: settings.units == unit) {
                        let words = unit == .pounds ? "Weights in pounds." : "Weights in kilograms."
                        settings.set([.units: .name(unit.rawValue)], words: words, offerIn: journal)
                        choosingUnits = false
                    }
                }
            }
        }
    }

    private func question(_ count: Int) -> some View {
        FlowPage(
            count == 1 ? "Sign out and lose 1 change?" : "Sign out and lose \(count) changes?",
            back: { unsynced = nil },
            primary: FlowAction("Stay signed in") { unsynced = nil },
            secondary: FlowAction("Sign out and lose them", enabled: !busy) { signOut(discarding: true) }
        )
    }

    private func signOut(discarding: Bool) {
        busy = true
        problem = nil
        Task {
            let failure = await app.signOut(discardUnsynced: discarding)
            busy = false
            switch failure {
            case nil: break
            case .unsynced(let count): unsynced = count
            case .failed:
                unsynced = nil
                problem = "Couldn't sign out. Try again."
            }
        }
    }
}
