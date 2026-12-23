import SwiftUI

enum SettingsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("settings") { _ in SettingsScreen() },
            RenderCase("settings-privacy") { _ in PrivacySettingsScreen() },
            RenderCase("settings-tracking") { _ in TrackingSettingsScreen() },
            RenderCase("settings-tracking-food", prepare: SpineRenders.chooseFood) { _ in TrackingSettingsScreen() },
            RenderCase("settings-appearance") { _ in AppearanceSettingsScreen() },
            RenderCase("settings-data", seed: .needsDue) { _ in DataSettingsScreen() },
            RenderCase("settings-neon", theme: .neon) { _ in SettingsScreen() },
            RenderCase("settings-tracking-neon", theme: .neon) { _ in TrackingSettingsScreen() },
            RenderCase("settings-tracking-terminal", theme: .terminal) { _ in TrackingSettingsScreen() },
            RenderCase("settings-reminders-terminal", theme: .terminal) { _ in RemindersScreen() },
        ]
    }
}
