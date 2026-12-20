/// What the account pages say about a failure. Never the SDK's message, and nothing that tells whether an account
/// uses an email the person has not signed in with.
enum AccountWords {
    static let resetSent = "If an account uses this email, a link is on its way."

    static func failure(_ failure: AccountFailure?) -> String? {
        switch failure {
        case nil, .cancelled: nil
        case .wrongPassword: "Wrong password."
        case .emailInUse: "That email already has an account."
        case .badEmail: "That isn't an email address."
        case .weakPassword: "Use at least 6 characters."
        case .offline: "No connection. Try again when you're online."
        case .tooManyTries: "Too many tries. Wait a few minutes and try again."
        case .needsProof, .failed: "That didn't work. Try again."
        }
    }

    static func proof(_ failure: AccountFailure?, apple: Bool) -> String? {
        if apple && failure == .wrongPassword { return "That isn't the Apple ID on this account." }
        return Self.failure(failure)
    }

    static func linkApple(_ failure: AccountFailure?) -> String? {
        if failure == .emailInUse { return "That Apple ID already has its own account." }
        return Self.failure(failure)
    }
}
