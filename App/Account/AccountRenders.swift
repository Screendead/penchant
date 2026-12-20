import SwiftUI

enum AccountRenders {
    @MainActor static var cases: [RenderCase] {
        let shown = PreviewAccountBackend().shown
        var unverified = shown
        unverified.name = nil
        unverified.emailVerified = false
        var apple = shown
        apple.hasApple = true
        let address = ["new", "example.com"].joined(separator: "@")
        return [
            RenderCase("settings-you") { _ in YouSettingsScreen(stage: .page, details: shown) },
            RenderCase("settings-you-unverified") { _ in
                YouSettingsScreen(stage: .page, details: unverified, linkSent: true)
            },
            RenderCase("settings-you-name") { _ in YouSettingsScreen(stage: .name, details: shown) },
            RenderCase("settings-sign-out") { _ in YouSettingsScreen(stage: .signingOut, details: shown) },
            RenderCase("settings-unsynced") { _ in YouSettingsScreen(unsynced: 3) },
            RenderCase("change-email") { _ in ChangeEmailFlow() },
            RenderCase("change-email-problem") { _ in
                ChangeEmailFlow(stage: .address, email: address, problem: AccountWords.failure(.emailInUse))
            },
            RenderCase("change-email-sent") { _ in ChangeEmailFlow(stage: .sent(address)) },
            RenderCase("prove-identity") { _ in ProveIdentityPage(details: shown) { _ in } },
            RenderCase("prove-identity-wrong") { _ in
                ProveIdentityPage(details: shown, problem: AccountWords.proof(.wrongPassword, apple: false)) { _ in }
            },
            RenderCase("prove-identity-apple") { _ in ProveIdentityPage(details: apple) { _ in } },
            RenderCase("sign-in-forgot-password", phase: .signedOut) { _ in
                EmailSignInScreen(back: {}, page: 1, email: "x", note: AccountWords.resetSent)
            },
        ]
    }
}
