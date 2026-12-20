@preconcurrency import FirebaseAuth
import Foundation
import Store

// Delete account's two Auth calls. firebase.google.com/docs/auth/ios/apple: an account made with Apple has its token
// revoked with the authorization code from a fresh Sign in with Apple, before the user is deleted.
// /docs/auth/ios/manage-users: deleting a user needs a recent sign-in, else FIRAuthErrorCodeRequiresRecentLogin.

extension AccountAuth {
    public func revokeApple(authorizationCode: String) async throws(EraseFailure) {
        do { try await auth.revokeToken(withAuthorizationCode: authorizationCode) } catch {
            throw Self.eraseFailure(error)
        }
    }

    /// Deletes the signed-in user if it is `uid`. Nobody signed in, or a server that no longer knows the user,
    /// counts as done: a resumed run repeats this step. A different signed-in user is never deleted.
    public func deleteUser(uid: String) async throws(EraseFailure) {
        guard let user = auth.currentUser else { return }
        guard user.uid == uid else { throw .failed }
        do { try await user.delete() } catch {
            switch Self.deleteAnswer(error) {
            case .gone: try? auth.signOut()
            case .failure(let failure): throw failure
            }
        }
    }

    enum DeleteAnswer: Equatable {
        /// A kill landed after the server deleted the user.
        case gone
        case failure(EraseFailure)
    }

    static func deleteAnswer(_ error: Error) -> DeleteAnswer {
        let e = error as NSError
        guard e.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: e.code) else { return .failure(.failed) }
        switch code {
        case .userNotFound, .userTokenExpired, .invalidUserToken: return .gone
        case .requiresRecentLogin: return .failure(.needsProof)
        case .networkError: return .failure(.offline)
        default: return .failure(.failed)
        }
    }

    static func eraseFailure(_ error: Error) -> EraseFailure {
        let e = error as NSError
        return e.domain == AuthErrorDomain && e.code == AuthErrorCode.networkError.rawValue ? .offline : .failed
    }
}
