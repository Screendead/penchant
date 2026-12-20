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

    func details() async -> AccountDetails? { nil }
    func setName(_ name: String?) async -> AccountFailure? { .failed }
    func changeEmail(to email: String) async -> AccountFailure? { .failed }
    func linkApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> AccountFailure? { .failed }
    func sendPasswordReset(email: String) async {}
    func prove(_ proof: IdentityProof) async -> AccountFailure? { .failed }
}
