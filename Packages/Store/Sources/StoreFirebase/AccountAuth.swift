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

/// Why an account change failed, as a code the account page words. Never the SDK's message.
public enum AccountChangeFailure: Error, Equatable, Sendable {
    case wrongPassword, emailInUse, badEmail, weakPassword, offline, tooManyTries, noAccount
    /// The sign-in is too old for this change.
    case needsRecentSignIn
    /// The Apple ID given to prove identity is not the one on this account.
    case wrongAppleID
    /// The account already has this way of signing in.
    case alreadyLinked
    case other(Int)

    init(_ error: Error) {
        let e = error as NSError
        guard e.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: e.code) else {
            self = .other(e.code)
            return
        }
        switch code {
        case .wrongPassword, .invalidCredential: self = .wrongPassword
        case .userNotFound, .userDisabled: self = .noAccount
        case .emailAlreadyInUse, .credentialAlreadyInUse, .accountExistsWithDifferentCredential: self = .emailInUse
        case .weakPassword: self = .weakPassword
        case .invalidEmail, .invalidRecipientEmail: self = .badEmail
        case .networkError: self = .offline
        case .tooManyRequests: self = .tooManyTries
        case .requiresRecentLogin, .userTokenExpired: self = .needsRecentSignIn
        case .userMismatch: self = .wrongAppleID
        case .providerAlreadyLinked: self = .alreadyLinked
        default: self = .other(e.code)
        }
    }
}

public struct AccountInfo: Equatable, Sendable {
    public let name: String?
    public let email: String?
    public let emailVerified: Bool
    public let hasApple: Bool
    public let hasPassword: Bool
}

enum AppleProvider {
    static let id = "apple.com"
}

public struct SignedIn: Equatable, Sendable {
    public let uid: String
    public let isAnonymous: Bool
    /// What the server asks before Claude answers (`functions/caller.js`): Sign in with Apple linked counts, whatever
    /// the account's own address, since Apple verified theirs.
    public let emailVerified: Bool
}

/// Every Auth call the app makes. Email and Sign in with Apple; no new guest accounts, but a frozen-app guest
/// session inherited at cutover is linked, keeping its uid.
public struct AccountAuth: @unchecked Sendable {
    let auth: Auth

    public init(_ handles: FirebaseHandles) { auth = handles.auth }

    public var current: SignedIn? { auth.currentUser.map(Self.signedIn) }

    static func signedIn(_ u: User) -> SignedIn {
        SignedIn(
            uid: u.uid, isAnonymous: u.isAnonymous,
            emailVerified: u.isEmailVerified || u.providerData.contains { $0.providerID == AppleProvider.id })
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
        let made = try await run { try await auth.createUser(withEmail: email, password: password).user }
        // The account exists by now, and the app offers to send the link again.
        try? await auth.currentUser?.sendEmailVerification()
        return made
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

    /// Asks the server again who is signed in, so a verified email shows without signing out. The token is renewed
    /// too: a reload leaves it saying, for up to an hour, what the account was before.
    public func reload() async throws(AuthFailure) -> SignedIn {
        guard let user = auth.currentUser else { throw .noAccount }
        do {
            try await user.reload()
            _ = try await user.getIDTokenResult(forcingRefresh: true)
        } catch { throw AuthFailure(error) }
        return Self.signedIn(auth.currentUser ?? user)
    }

    public func signOut() throws(AuthFailure) {
        do { try auth.signOut() } catch { throw AuthFailure(error) }
    }

    // MARK: The account page

    /// The signed-in account as Settings › You shows it, read live: a `User` held from before a link or reload
    /// is a snapshot without it.
    public var details: AccountInfo? {
        guard let user = auth.currentUser else { return nil }
        let providers = Set(user.providerData.map(\.providerID))
        let name = user.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return AccountInfo(
            name: name?.isEmpty == false ? name : nil, email: user.email, emailVerified: user.isEmailVerified,
            hasApple: providers.contains(AppleProvider.id), hasPassword: providers.contains(EmailAuthProvider.id))
    }

    /// Nil clears the name. The SDK leaves a nil name out of the request, so clearing sends an empty one.
    public func setName(_ name: String?) async throws(AccountChangeFailure) {
        try await change { user in
            let request = user.createProfileChangeRequest()
            request.displayName = name ?? ""
            try await request.commitChanges()
        }
    }

    /// Sends a link to `email`; the address changes only once it is opened there
    /// (firebase.google.com/docs/auth/ios/manage-users, "Set a user's email address").
    public func changeEmail(to email: String) async throws(AccountChangeFailure) {
        try await change { user in try await user.sendEmailVerification(beforeUpdatingEmail: email) }
    }

    /// Links Sign in with Apple to the signed-in account, same uid (firebase.google.com/docs/auth/ios/account-linking).
    /// An Apple ID that already has an account is refused and never merged.
    public func linkApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async throws(AccountChangeFailure) {
        let credential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: rawNonce, fullName: fullName)
        try await change { user in
            _ = try await user.link(with: credential)
            try await user.reload()
        }
    }

    /// Never says whether an account uses `email`, so every outcome is the same to the caller.
    public func sendPasswordReset(email: String) async {
        try? await auth.sendPasswordReset(withEmail: email)
    }

    /// The password again, for a change that needs a recent sign-in.
    public func reauthenticate(password: String) async throws(AccountChangeFailure) {
        try await change { user in
            guard let email = user.email else { throw AccountChangeFailure.noAccount }
            _ = try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
        }
    }

    /// A fresh Sign in with Apple, for a change that needs a recent sign-in (firebase.google.com/docs/auth/ios/apple,
    /// "Reauthentication and account linking").
    public func reauthenticateWithApple(idToken: String, rawNonce: String) async throws(AccountChangeFailure) {
        let credential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: rawNonce, fullName: nil)
        try await change { user in _ = try await user.reauthenticate(with: credential) }
    }

    func change(_ body: (User) async throws -> Void) async throws(AccountChangeFailure) {
        guard let user = auth.currentUser else { throw .noAccount }
        do { try await body(user) } catch let failure as AccountChangeFailure { throw failure } catch {
            throw AccountChangeFailure(error)
        }
    }

    func run(_ body: () async throws -> User) async throws(AuthFailure) -> SignedIn {
        do { return Self.signedIn(try await body()) } catch { throw AuthFailure(error) }
    }
}

final class HandleBox: @unchecked Sendable {
    let handle: AuthStateDidChangeListenerHandle
    init(_ h: AuthStateDidChangeListenerHandle) { handle = h }
}
