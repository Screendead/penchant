@preconcurrency import FirebaseAuth
import Foundation

/// Why sign-in failed, as a code the sign-in page words. Never the SDK's message, which can quote what was typed.
public enum AuthFailure: Error, Equatable, Sendable {
    case wrongPassword, noAccount, emailInUse, weakPassword, badEmail, offline, tooManyTries, keychain
    case other(Int)

    init(_ error: Error) {
        let e = error as NSError
        guard e.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: e.code) else {
            self = .other(e.code)
            return
        }
        switch code {
        case .wrongPassword, .invalidCredential: self = .wrongPassword
        case .userNotFound: self = .noAccount
        case .emailAlreadyInUse, .credentialAlreadyInUse: self = .emailInUse
        case .weakPassword: self = .weakPassword
        case .invalidEmail: self = .badEmail
        case .networkError: self = .offline
        case .tooManyRequests: self = .tooManyTries
        case .keychainError: self = .keychain
        default: self = .other(e.code)
        }
    }
}

public struct SignedIn: Equatable, Sendable {
    public let uid: String
    public let isAnonymous: Bool
    public let emailVerified: Bool
}

/// Every Auth call the app makes. Email and Sign in with Apple; no new guest accounts, but a frozen-app guest
/// session inherited at cutover is linked, keeping its uid.
public struct AccountAuth: @unchecked Sendable {
    let auth: Auth

    public init(_ handles: FirebaseHandles) { auth = handles.auth }

    public var current: SignedIn? { auth.currentUser.map(Self.signedIn) }

    static func signedIn(_ u: User) -> SignedIn {
        SignedIn(uid: u.uid, isAnonymous: u.isAnonymous, emailVerified: u.isEmailVerified)
    }

    /// The signed-in user now and on every change. The app makes a store per uid from this and tears the old one
    /// down first.
    public func changes() -> AsyncStream<SignedIn?> {
        AsyncStream { continuation in
            let handle = auth.addStateDidChangeListener { _, user in continuation.yield(user.map(Self.signedIn)) }
            let box = HandleBox(handle)
            let auth = auth
            continuation.onTermination = { _ in auth.removeStateDidChangeListener(box.handle) }
        }
    }

    public func signIn(email: String, password: String) async throws(AuthFailure) -> SignedIn {
        try await run { try await auth.signIn(withEmail: email, password: password).user }
    }

    public func createAccount(email: String, password: String) async throws(AuthFailure) -> SignedIn {
        try await run { try await auth.createUser(withEmail: email, password: password).user }
    }

    /// Sign in with Apple's credential exchange: the identity token and the raw nonce whose SHA-256 the request
    /// carried. The UI that asks Apple comes later.
    public func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async throws(AuthFailure)
        -> SignedIn
    {
        let credential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: rawNonce, fullName: fullName)
        if let user = auth.currentUser, user.isAnonymous {
            return try await run { try await user.link(with: credential).user }
        }
        return try await run { try await auth.signIn(with: credential).user }
    }

    /// Links an email to a frozen-app guest session: same uid, nothing moves.
    public func linkEmail(email: String, password: String) async throws(AuthFailure) -> SignedIn {
        guard let user = auth.currentUser else { throw .noAccount }
        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        return try await run { try await user.link(with: credential).user }
    }

    public func sendVerificationEmail() async throws(AuthFailure) {
        guard let user = auth.currentUser else { throw .noAccount }
        do { try await user.sendEmailVerification() } catch { throw AuthFailure(error) }
    }

    /// Asks the server again who is signed in, so a verified email shows without signing out.
    public func reload() async throws(AuthFailure) -> SignedIn {
        guard let user = auth.currentUser else { throw .noAccount }
        do { try await user.reload() } catch { throw AuthFailure(error) }
        return Self.signedIn(auth.currentUser ?? user)
    }

    public func signOut() throws(AuthFailure) {
        do { try auth.signOut() } catch { throw AuthFailure(error) }
    }

    func run(_ body: () async throws -> User) async throws(AuthFailure) -> SignedIn {
        do { return Self.signedIn(try await body()) } catch { throw AuthFailure(error) }
    }
}

final class HandleBox: @unchecked Sendable {
    let handle: AuthStateDidChangeListenerHandle
    init(_ h: AuthStateDidChangeListenerHandle) { handle = h }
}
