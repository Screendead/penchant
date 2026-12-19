import SwiftUI

enum SettingsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("settings") { _ in SettingsScreen() },
            RenderCase("settings-unsynced") { _ in SettingsScreen(unsynced: 3) },
            RenderCase("settings-appearance") { _ in AppearanceSettingsScreen() },
        ]
    }
}
