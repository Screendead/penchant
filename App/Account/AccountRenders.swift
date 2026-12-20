import SwiftUI

enum AccountRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("settings-you") { _ in YouSettingsScreen() },
            RenderCase("settings-unsynced") { _ in YouSettingsScreen(unsynced: 3) },
            RenderCase("change-email") { _ in ChangeEmailFlow() },
            RenderCase("prove-identity") { _ in ProveIdentityPage(details: PreviewAccountBackend().shown) { _ in } },
        ]
    }
}
