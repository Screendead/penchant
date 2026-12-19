import Kit
import SwiftUI

// Settings' pages beyond the first. Each row reads and writes `SettingsModel` by its `SettingKey`.

struct AppearanceSettingsScreen: View {
    var body: some View { SettingsPage(title: "Appearance") }
}

struct YouSettingsScreen: View {
    var body: some View { SettingsPage(title: "You") }
}

struct PrivacySettingsScreen: View {
    var body: some View { SettingsPage(title: "Privacy") }
}

struct DataSettingsScreen: View {
    var body: some View { SettingsPage(title: "Your data") }
}

struct AboutSettingsScreen: View {
    var body: some View { SettingsPage(title: "About") }
}

/// A settings page with only its name, until its owner fills it.
struct SettingsPage: View {
    let title: String
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Settings", back: { navigator.back() }) {
            Text(title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        }
    }
}
