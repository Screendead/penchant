import Kit
import SwiftUI

/// Settings: a row per page, each a title only, grouped by what they are about, the most used first. Sign out is
/// under You.
struct SettingsScreen: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page(navigator.place.name, back: { navigator.back() }) {
            Text("Settings").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            RowGroup {
                LinkRow("What you track") { navigator.open(.settingsTracking) }
                LinkRow("Reminders") { navigator.open(.settingsReminders) }
                LinkRow("Appearance") { navigator.open(.settingsAppearance) }
            }
            RowGroup {
                LinkRow("You") { navigator.open(.settingsYou) }
                LinkRow("Privacy") { navigator.open(.settingsPrivacy) }
                LinkRow("Your data") { navigator.open(.settingsData) }
            }
            RowGroup {
                LinkRow("About") { navigator.open(.settingsAbout) }
            }
        }
    }
}
