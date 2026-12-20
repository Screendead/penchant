import Foundation
import Store
import StoreFirebase

extension LiveBackend {
    var account: (any AccountBackend)? { LiveAccount(auth: auth, files: files, backend: self) }
}

/// The account page's calls on Firebase Auth. The erase half is in `LiveErase.swift`.
struct LiveAccount: AccountBackend {
    let auth: AccountAuth
    let files: URL
    let backend: LiveBackend

    func details() async -> AccountDetails? {
        // A reload picks up what changed outside the app, such as an address verified or changed by its link; the
        // snapshot already held still answers when it fails.
        _ = try? await auth.reload()
        return auth.details.map {
            AccountDetails(
                name: $0.name, email: $0.email, emailVerified: $0.emailVerified, hasApple: $0.hasApple,
                hasPassword: $0.hasPassword)
        }
    }

    func setName(_ name: String?) async -> AccountFailure? {
        await attempt { () async throws(AccountChangeFailure) in try await auth.setName(name) }
    }

    func changeEmail(to email: String) async -> AccountFailure? {
        await attempt { () async throws(AccountChangeFailure) in try await auth.changeEmail(to: email) }
    }

    func linkApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> AccountFailure? {
        await attempt { () async throws(AccountChangeFailure) in
            do throws(AccountChangeFailure) {
                try await auth.linkApple(idToken: idToken, rawNonce: rawNonce, fullName: fullName)
            } catch {
                if error != .alreadyLinked { throw error }
            }
        }
    }

    func sendPasswordReset(email: String) async { await auth.sendPasswordReset(email: email) }

    func prove(_ proof: IdentityProof) async -> AccountFailure? {
        switch proof {
        case .password(let password):
            await attempt { () async throws(AccountChangeFailure) in try await auth.reauthenticate(password: password) }
        case .apple(let idToken, let rawNonce, _):
            await attempt { () async throws(AccountChangeFailure) in
                try await auth.reauthenticateWithApple(idToken: idToken, rawNonce: rawNonce)
            }
        }
    }

    private func attempt(_ body: () async throws(AccountChangeFailure) -> Void) async -> AccountFailure? {
        do {
            try await body()
            return nil
        } catch { return AccountFailure(error) }
    }
}

extension AccountFailure {
    init(_ failure: AccountChangeFailure) {
        self =
            switch failure {
            // The proof pages word a wrong Apple ID as wrong for this account, the same as a wrong password.
            case .wrongPassword, .wrongAppleID: .wrongPassword
            case .emailInUse: .emailInUse
            case .badEmail: .badEmail
            case .weakPassword: .weakPassword
            case .offline: .offline
            case .tooManyTries: .tooManyTries
            case .needsRecentSignIn: .needsProof
            case .alreadyLinked, .noAccount, .other: .failed
            }
    }
}
