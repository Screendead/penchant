import Kit
import SwiftUI

/// "Prove it's you": the password again, or Sign in with Apple again for an account with Apple. Used before delete
/// account, when a resumed erase needs it, and when a change of email is refused as too old a sign-in. `done`
/// gets the proof once the server accepted it, or nil when the person backed out.
struct ProveIdentityPage: View {
    let details: AccountDetails
    let done: (IdentityProof?) -> Void
    @Environment(AppModel.self) private var app
    @State private var password = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var note: String?
    @State private var apple = AppleSignIn()
    @FocusState private var focused: Bool

    init(details: AccountDetails, done: @escaping (IdentityProof?) -> Void) {
        self.init(details: details, problem: nil, done: done)
    }

    init(details: AccountDetails, problem: String?, done: @escaping (IdentityProof?) -> Void) {
        self.details = details
        self.done = done
        _problem = State(initialValue: problem)
    }

    var body: some View {
        if details.hasApple { applePage } else { passwordPage }
    }

    private var applePage: some View {
        FlowPage(
            "Sign in with Apple again", back: { done(nil) },
            primary: FlowAction("Sign in with Apple", enabled: !busy) { Task { await proveWithApple() } }
        ) {
            ProblemLine(text: problem)
        }
    }

    private var passwordPage: some View {
        FlowPage(
            "Your password", back: { done(nil) },
            primary: FlowAction("Continue", enabled: !password.isEmpty && !busy) { Task { await proveWithPassword() } },
            secondary: details.email == nil ? nil : FlowAction("Forgot password", enabled: !busy) { Task { await reset() } }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                KitField("Password", text: $password, kind: .password)
                    .accessibilityIdentifier("prove.password")
                    .submitLabel(.go)
                    .focused($focused)
                    .onSubmit { if !password.isEmpty && !busy { Task { await proveWithPassword() } } }
                ProblemLine(text: problem)
                if let note {
                    Text(note).type(TypeScale.body, .muted).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Space.s)
                }
            }
        }
        .onAppear { focused = true }
    }

    private func proveWithPassword() async {
        busy = true
        problem = nil
        note = nil
        defer { busy = false }
        let proof = IdentityProof.password(password)
        let failure = await prove(proof)
        if failure == nil {
            done(proof)
        } else {
            problem = AccountWords.proof(failure, apple: false)
        }
    }

    private func proveWithApple() async {
        busy = true
        problem = nil
        defer { busy = false }
        switch await apple.request() {
        case .cancelled: return
        case .failed: problem = AccountWords.failure(.failed)
        case .signedIn(let credential):
            guard let code = credential.authorizationCode else {
                problem = AccountWords.failure(.failed)
                return
            }
            let proof = IdentityProof.apple(idToken: credential.idToken, rawNonce: credential.rawNonce, authorizationCode: code)
            let failure = await prove(proof)
            if failure == nil {
                done(proof)
            } else {
                problem = AccountWords.proof(failure, apple: true)
            }
        }
    }

    private func prove(_ proof: IdentityProof) async -> AccountFailure? {
        guard let account = app.account else { return .failed }
        return await account.prove(proof)
    }

    private func reset() async {
        guard let email = details.email else { return }
        problem = nil
        await app.account?.sendPasswordReset(email: email)
        note = AccountWords.resetSent
    }
}
