import Kit
import SwiftUI

/// Settings: a row per page, each a title only. Sign out is under You.
struct SettingsScreen: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Today", back: { navigator.back() }) {
            Text("Settings").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                LinkRow("You") { navigator.open(.settingsYou) }
                LinkRow("Privacy") { navigator.open(.settingsPrivacy) }
                LinkRow("Reminders") { navigator.open(.settingsReminders) }
                LinkRow("Appearance") { navigator.open(.settingsAppearance) }
                LinkRow("Your data") { navigator.open(.settingsData) }
                LinkRow("About") { navigator.open(.settingsAbout) }
            }
            .padding(.top, Space.xxl)
        }
    }
}
