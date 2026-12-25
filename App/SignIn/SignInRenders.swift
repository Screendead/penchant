import Store
import SwiftUI

enum SignInRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("sign-in", phase: .signedOut) { _ in RootView() },
            RenderCase("sign-in-problem", phase: .signedOut) { _ in
                SignInScreen(problem: SignInFailure.offline.words)
            },
            RenderCase("sign-in-erase-owed", phase: .signedOut) { _ in
                SignInScreen(line: EraseWords.onSignIn(owed: true, elsewhere: false))
            },
            RenderCase("sign-in-deleted-elsewhere", phase: .signedOut) { _ in
                SignInScreen(line: EraseWords.onSignIn(owed: false, elsewhere: true))
            },
            RenderCase("sign-in-email", phase: .signedOut) { _ in EmailSignInScreen(back: {}) },
            RenderCase("sign-in-password", phase: .signedOut) { _ in
                EmailSignInScreen(back: {}, page: 1, email: "x", problem: SignInFailure.wrongPassword.words)
            },
            RenderCase("key-wait", phase: .waitingForKey) { _ in RootView() },
            RenderCase("key-wait-slow", phase: .waitingForKey) { _ in KeyWaitScreen(slow: true) },
            RenderCase("recovery-key", phase: .needsRecoveryKey(otherKeyHere: false)) { _ in RootView() },
            RenderCase("recovery-key-typo", phase: .needsRecoveryKey(otherKeyHere: true)) { _ in
                RecoveryKeyScreen(
                    otherKeyHere: true, text: "7K3M-QX2P-9RTB-H4VZ-0NWC-8DJE-5FSA-1GYK",
                    problem: UnlockResult.unreadable(.typo(position: 14)).words)
            },
            RenderCase("start-new-journal", phase: .needsRecoveryKey(otherKeyHere: false)) { _ in
                StartNewJournalScreen(back: {})
            },
            RenderCase("second-account", phase: .secondAccount) { _ in RootView() },
        ]
    }
}
