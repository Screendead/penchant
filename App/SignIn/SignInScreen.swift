import Kit
import Store
import SwiftUI

/// Sign in with Apple, and "Use email instead".
struct SignInScreen: View {
    @Environment(AppModel.self) private var app
    @State private var email: Bool
    @State private var busy = false
    @State private var problem: String?
    @State private var apple = AppleSignIn()
    private let shown: String?

    /// `line` holds the words an erase left there, for renders.
    init(email: Bool = false, problem: String? = nil, line: String? = nil) {
        shown = line
        _email = State(initialValue: email)
        _problem = State(initialValue: problem)
    }

    var body: some View {
        if email {
            EmailSignInScreen(back: { email = false })
        } else {
            FlowPage(
                "Penchant", centered: true,
                primary: FlowAction("Sign in with Apple", enabled: !busy) { Task { await signInWithApple() } },
                secondary: FlowAction("Use email instead", enabled: !busy) {
                    problem = nil
                    email = true
                }
            ) {
                if let line = shown ?? EraseWords.onSignIn(owed: app.eraseOwed, elsewhere: app.deletedElsewhere) {
                    Text(line).type(TypeScale.bodyL, .muted).multilineTextAlignment(.center)
                }
                ProblemLine(text: problem).multilineTextAlignment(.center)
            }
        }
    }

    private func signInWithApple() async {
        busy = true
        problem = nil
        defer { busy = false }
        switch await apple.request() {
        case .cancelled: return
        case .failed: problem = SignInFailure.other.words
        case .signedIn(let credential):
            let failure = await app.signInWithApple(
                idToken: credential.idToken, rawNonce: credential.rawNonce, fullName: credential.fullName)
            problem = failure?.words
        }
    }
}
