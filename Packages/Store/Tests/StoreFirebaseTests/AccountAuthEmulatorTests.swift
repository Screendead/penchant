@preconcurrency import FirebaseAuth
import Foundation
import StoreFirebase
import Testing

// The account page's Auth calls against the Auth emulator (tools/store-emulator-tests.sh).

private func address(_ label: String) -> String {
    ["\(label)\(UUID().uuidString.prefix(10).lowercased())", "example.test"].joined(separator: "@")
}

/// An unsigned token the Auth emulator accepts in place of Apple's.
private func fakeAppleToken(sub: String, email: String) -> String {
    #"{"sub":"\#(sub)","email":"\#(email)","email_verified":true}"#
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(1))) struct EmulatorAccountAuth {
    init() async throws { try await Emulators.warmUp() }

    @Test func detailsReadTheSignedInAccount() async throws {
        let h = try Emulators.app("details")
        let auth = AccountAuth(h)
        #expect(auth.details == nil)
        _ = try await Emulators.signUp(h)
        let details = try #require(auth.details)
        #expect(details.email == h.auth.currentUser?.email)
        #expect(details.hasPassword)
        #expect(!details.hasApple)
        #expect(!details.emailVerified)
        #expect(details.name == nil)
    }

    @Test func aNewAccountIsSentItsLinkAndLinkingAppleIsEnoughForClaude() async throws {
        let h = try Emulators.app("created")
        let auth = AccountAuth(h)
        let email = address("created")
        let made = try await auth.createAccount(email: email, password: Emulators.password)
        #expect(!made.emailVerified)
        #expect(try await Emulators.linksSent(to: email) == 1)
        try await auth.linkApple(idToken: fakeAppleToken(sub: "created-\(made.uid)", email: address("apple")), rawNonce: "n", fullName: nil)
        #expect(auth.current?.emailVerified == true)
        #expect(auth.details?.emailVerified == false)
    }

    @Test func aNameIsSetAndCleared() async throws {
        let h = try Emulators.app("name")
        let auth = AccountAuth(h)
        _ = try await Emulators.signUp(h)
        try await auth.setName("Sam")
        _ = try await auth.reload()
        #expect(auth.details?.name == "Sam")
        try await auth.setName(nil)
        _ = try await auth.reload()
        #expect(auth.details?.name == nil)
    }

    @Test func provingWithThePasswordChecksIt() async throws {
        let h = try Emulators.app("prove")
        let auth = AccountAuth(h)
        _ = try await Emulators.signUp(h)
        await #expect(throws: AccountChangeFailure.wrongPassword) { try await auth.reauthenticate(password: Emulators.wrongPassword) }
        try await auth.reauthenticate(password: Emulators.password)
    }

    @Test func changingTheEmailWaitsForItsLink() async throws {
        let h = try Emulators.app("email")
        let auth = AccountAuth(h)
        _ = try await Emulators.signUp(h)
        let before = auth.details?.email
        try await auth.changeEmail(to: address("next"))
        _ = try await auth.reload()
        #expect(auth.details?.email == before)
    }

    @Test func aPasswordResetNeverSaysWhetherTheAccountExists() async throws {
        let h = try Emulators.app("reset")
        let auth = AccountAuth(h)
        // Returns nothing and throws nothing for an address with no account.
        await auth.sendPasswordReset(email: address("nobody"))
        await auth.sendPasswordReset(email: "not an address")
    }

    @Test func appleIsLinkedToTheSameAccountAndProvesIdentity() async throws {
        let h = try Emulators.app("apple")
        let auth = AccountAuth(h)
        let uid = try await Emulators.signUp(h)
        let sub = "apple-\(UUID().uuidString.prefix(8))"
        let token = fakeAppleToken(sub: sub, email: address("apple"))
        try await auth.linkApple(idToken: token, rawNonce: "nonce", fullName: nil)
        let details = try #require(auth.details)
        #expect(details.hasApple)
        #expect(details.hasPassword)
        #expect(h.auth.currentUser?.uid == uid)
        // The emulator accepts any Apple ID here; a different one is refused only by the real service.
        try await auth.reauthenticateWithApple(idToken: token, rawNonce: "nonce")
    }
}
