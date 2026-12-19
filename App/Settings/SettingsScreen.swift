import Kit
import Store
import SwiftUI

/// Settings: a row per page, and Sign out, asking first when changes have not reached the server.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var unsynced: Int?
    @State private var busy = false
    @State private var problem: String?

    init(unsynced: Int? = nil) { _unsynced = State(initialValue: unsynced) }

    var body: some View {
        Group {
            if let unsynced { question(unsynced) } else { settings }
        }
        .changes(on: unsynced)
    }

    private var settings: some View {
        Page("Today", back: { navigator.back() }) {
            Text("Settings").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                LinkRow("Reminders") { navigator.open(.settingsReminders) }
                LinkRow("Appearance") { navigator.open(.settingsAppearance) }
                LinkRow("You") { navigator.open(.settingsYou) }
                LinkRow("Privacy") { navigator.open(.settingsPrivacy) }
                LinkRow("Your data") { navigator.open(.settingsData) }
                LinkRow("About") { navigator.open(.settingsAbout) }
            }
            .padding(.top, Space.xxl)
            LinkRow("Sign out", chevron: false) { signOut(discarding: false) }
                .disabled(busy)
                .padding(.top, Space.xl)
            ProblemLine(text: problem)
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
