import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// One Sign in with Apple request. Firebase checks that the identity token carries the SHA-256 of `rawNonce`.
@MainActor final class AppleSignIn: NSObject {
    struct Credential {
        let idToken: String
        let rawNonce: String
        let fullName: PersonNameComponents?
        /// One use, short-lived: revokes Apple's token when the account is deleted. Never stored or logged.
        let authorizationCode: String?
    }

    enum Outcome {
        case signedIn(Credential)
        case cancelled
        case failed
    }

    private var continuation: CheckedContinuation<Outcome, Never>?
    private var controller: ASAuthorizationController?
    private var rawNonce = ""

    func request() async -> Outcome {
        guard continuation == nil else { return .cancelled }
        guard let nonce = Self.randomNonce() else { return .failed }
        rawNonce = nonce
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    private func finish(_ outcome: Outcome) {
        continuation?.resume(returning: outcome)
        continuation = nil
        controller = nil
    }

    static func randomNonce(length: Int = 32) -> String? {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        var bytes = [UInt8](repeating: 0, count: length)
        guard SecRandomCopyBytes(kSecRandomDefault, length, &bytes) == errSecSuccess else { return nil }
        return String(bytes.map { charset[Int($0) % charset.count] })
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

extension AppleSignIn: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let data = credential.identityToken, let token = String(data: data, encoding: .utf8)
        else { return finish(.failed) }
        let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        finish(
            .signedIn(
                Credential(idToken: token, rawNonce: rawNonce, fullName: credential.fullName, authorizationCode: code)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        let code = (error as? ASAuthorizationError)?.code
        finish(code == .canceled ? .cancelled : .failed)
    }
}

extension AppleSignIn: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first {
            return window
        }
        guard let scene = scenes.first else { preconditionFailure("Sign in with Apple with no window scene") }
        return UIWindow(windowScene: scene)
    }
}
