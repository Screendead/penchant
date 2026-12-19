import SwiftUI

enum SettingsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("settings") { _ in SettingsScreen() },
            RenderCase("settings-you") { _ in YouSettingsScreen() },
            RenderCase("settings-unsynced") { _ in YouSettingsScreen(unsynced: 3) },
            RenderCase("settings-privacy") { _ in PrivacySettingsScreen() },
            RenderCase("settings-tracking") { _ in TrackingSettingsScreen() },
            RenderCase("settings-tracking-food", prepare: SpineRenders.chooseFood) { _ in TrackingSettingsScreen() },
            RenderCase("settings-appearance") { _ in AppearanceSettingsScreen() },
            RenderCase("settings-data", seed: .needsDue) { _ in DataSettingsScreen() },
            RenderCase("settings-about") { _ in AboutSettingsScreen() },
        ]
    }
}
