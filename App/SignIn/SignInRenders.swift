import SwiftUI

enum SignInRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("sign-in", phase: .signedOut) { _ in RootView() },
            RenderCase("sign-in-email", phase: .signedOut) { _ in EmailSignInScreen(back: {}) },
            RenderCase("key-wait", phase: .waitingForKey) { _ in RootView() },
            RenderCase("recovery-key", phase: .needsRecoveryKey(otherKeyHere: false)) { _ in RootView() },
            RenderCase("start-new-journal", phase: .needsRecoveryKey(otherKeyHere: false)) { _ in
                StartNewJournalScreen(back: {})
            },
            RenderCase("second-account", phase: .secondAccount) { _ in RootView() },
            RenderCase("settings") { _ in SettingsScreen() },
        ]
    }
}
