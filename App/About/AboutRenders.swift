import SwiftUI

enum AboutRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("settings-about") { _ in AboutSettingsScreen() },
            RenderCase("settings-licences") { _ in LicencesScreen() },
            RenderCase("settings-diagnostics") { _ in DiagnosticsScreen() },
            RenderCase("debug-bundle") { _ in DebugBundleFlow() },
        ]
    }
}
