import Kit
import SwiftUI

/// "Prove it's you": the password again, or Sign in with Apple again for an account with Apple. Used before delete
/// account, when a resumed erase needs it, and when a change of email is refused as too old a sign-in. `done`
/// gets the proof once the server accepted it, or nil when the person backed out.
struct ProveIdentityPage: View {
    let details: AccountDetails
    let done: (IdentityProof?) -> Void
    @State private var password = ""

    var body: some View {
        FlowPage(
            details.hasApple ? "Sign in with Apple again" : "Your password", back: { done(nil) },
            primary: FlowAction("Continue", enabled: false) {}
        ) {
            if !details.hasApple {
                SecureField("Password", text: $password).textContentType(.password).type(TypeScale.rowTitle)
            }
        }
    }
}
