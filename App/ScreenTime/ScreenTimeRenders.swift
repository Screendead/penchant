import SwiftUI

enum ScreenTimeRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("screen-time-setup") { _ in ScreenTimeSetupFlow(step: .ask) },
            RenderCase("screen-time-setup-choose") { _ in
                ScreenTimeSetupFlow(step: .choose).environment(\.screenTime, PreviewScreenTime(access: .allowed))
            },
            RenderCase("screen-time-setup-denied") { _ in
                ScreenTimeSetupFlow(step: .denied).environment(\.screenTime, PreviewScreenTime(access: .denied))
            },
            RenderCase("screen-time-settings-off") { _ in ScreenTimeSettingsScreen(shown: .off) },
            RenderCase("screen-time-settings-on") { _ in
                ScreenTimeSettingsScreen(shown: .on).environment(\.screenTime, PreviewScreenTime(access: .allowed))
            },
            RenderCase("screen-time-settings-denied") { _ in
                ScreenTimeSettingsScreen(shown: .denied).environment(\.screenTime, PreviewScreenTime(access: .denied))
            },
        ]
    }
}
