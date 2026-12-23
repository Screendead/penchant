import Kit
import Store
import SwiftUI

/// Email and password: sign in, or make the account. Two pages: the email, then the password.
struct EmailSignInScreen: View {
    let back: () -> Void
    @Environment(AppModel.self) private var app
    @State private var page: Int
    @State private var email: String
    @State private var password = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var note: String?
    private enum Field { case email, password }
    @FocusState private var focused: Field?

    init(back: @escaping () -> Void) { self.init(back: back, page: 0) }

    init(back: @escaping () -> Void, page: Int, email: String = "", problem: String? = nil, note: String? = nil) {
        self.back = back
        _page = State(initialValue: page)
        _email = State(initialValue: email)
        _problem = State(initialValue: problem)
        _note = State(initialValue: note)
    }

    private var trimmed: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        FlowSteps(page) { shown in
            if shown == 0 { emailPage } else { passwordPage }
        }
    }

    private var emailPage: some View {
        FlowPage(
            "Your email", page: 0, of: 2, back: back, leave: FlowAction("Close", action: back),
            primary: FlowAction("Continue", enabled: trimmed.contains("@")) { turn(to: 1) }
        ) {
            KitField("Email", text: $email)
                .accessibilityIdentifier("signin.email")
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focused, equals: .email)
                .onAppear { focused = .email }
                .onSubmit { if trimmed.contains("@") { turn(to: 1) } }
        }
    }

    private var passwordPage: some View {
        FlowPage(
            "Your password", page: 1, of: 2, back: { turn(to: 0) }, leave: FlowAction("Close", action: back),
            primary: FlowAction("Sign in", enabled: !password.isEmpty && !busy) { submit(create: false) },
            secondary: FlowAction("Create an account", enabled: !password.isEmpty && !busy) { submit(create: true) }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                KitField("Password", text: $password, kind: .password)
                    .accessibilityIdentifier("signin.password")
                    .submitLabel(.go)
                    .focused($focused, equals: .password)
                    // As it arrives: asked for as the page turns, the keyboard stays with the page going out.
                    .onAppear { focused = .password }
                    .onSubmit { if !password.isEmpty { submit(create: false) } }
                ProblemLine(text: problem)
                if let note {
                    Text(note).type(TypeScale.body, .muted).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Space.s)
                }
                QuietButton("Forgot password") { Task { await forgot() } }
                    .disabled(busy)
                    .padding(.top, Space.m)
            }
        }
    }

    private func turn(to next: Int) {
        problem = nil
        note = nil
        page = next
    }

    private func submit(create: Bool) {
        note = nil
        // Checked before asking, so a short password never tells whether the address already has an account.
        if create && password.count < Self.shortestPassword {
            problem = SignInFailure.weakPassword.words
            return
        }
        busy = true
        problem = nil
        Task {
            let failure =
                create
                ? await app.createAccount(email: trimmed, password: password)
                : await app.signIn(email: trimmed, password: password)
            busy = false
            problem = create ? failure?.createWords : failure?.words
        }
    }

    /// Firebase Auth's own floor (`weakPassword`).
    private static let shortestPassword = 6

    /// Answers the same whether or not an account uses the email.
    private func forgot() async {
        problem = nil
        note = AccountWords.resetSent
        await app.account?.sendPasswordReset(email: trimmed)
    }
}
