import Kit
import SwiftUI

/// Change email: the new address, then a link sent to it; the email changes once the link is opened.
struct ChangeEmailFlow: View {
    @Environment(Navigator.self) private var navigator
    @State private var email = ""

    var body: some View {
        FlowPage(
            "Your new email", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Send the link", enabled: false) {}
        ) {
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .type(TypeScale.rowTitle)
        }
    }
}
