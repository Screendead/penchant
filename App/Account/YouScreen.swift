import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Settings › You, the account page: name, email and whether it is verified, Sign in with Apple, Units, App lock,
/// Sign out and Delete account. Sign out asks once, then asks again only when changes have not reached the server.
struct YouSettingsScreen: View {
    enum Stage: Equatable {
        case page, name, units, signingOut
        case unsynced(Int)
        case proving(AccountDetails)
    }

    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.scenePhase) private var scenePhase
    @State private var stage: Stage
    @State private var busy = false
    @State private var problem: String?
    @State private var details: AccountDetails?
    @State private var linkSent = false
    @State private var name = ""
    @State private var apple = AppleSignIn()
    @FocusState private var nameFocused: Bool

    init(unsynced: Int? = nil) { self.init(stage: unsynced.map(Stage.unsynced) ?? .page) }

    init(stage: Stage, details: AccountDetails? = nil, linkSent: Bool = false) {
        _stage = State(initialValue: stage)
        _details = State(initialValue: details)
        _linkSent = State(initialValue: linkSent)
        _name = State(initialValue: details?.name ?? "")
    }

    var body: some View {
        Group {
            switch stage {
            case .page: page
            case .name: namePage
            case .units: units
            case .signingOut: signOutQuestion
            case .unsynced(let count): unsyncedQuestion(count)
            case .proving(let shown):
                ProveIdentityPage(details: shown) { proof in
                    stage = .page
                    if proof != nil { Task { await linkApple(proved: true) } }
                }
            }
        }
        .changes(on: stage)
        .task { if details == nil { await refresh() } }
        .onChange(of: scenePhase) { _, phase in
            // Back from Mail with the verification link opened.
            if phase == .active { Task { await refresh() } }
        }
    }

    // MARK: The page

    private var page: some View {
        SettingsPage(title: "You") {
            VStack(spacing: 0) {
                if let details {
                    LinkRow("Name", value: details.name) {
                        name = details.name ?? ""
                        stage = .name
                    }
                    LinkRow("Email", value: details.email ?? "None") { navigator.start(.changeEmail) }
                    if details.email != nil { verifyRow(details) }
                    appleRow(details)
                }
                LinkRow("Units", value: settings.units == .pounds ? "Pounds" : "Kilograms") { stage = .units }
                LinkRow(AppLockWords.row, value: app.appLock.on ? "On" : "Off") { navigator.open(.settingsAppLock) }
                LinkRow("Sign out", chevron: false) { stage = .signingOut }
                if DeleteAccountFlow.offered {
                    LinkRow("Delete account", ink: .danger) { navigator.start(.deleteAccount) }
                }
            }
            .disabled(busy)
            .padding(.top, Space.xxl)
            ProblemLine(text: problem)
        }
    }

    @ViewBuilder private func verifyRow(_ details: AccountDetails) -> some View {
        if details.emailVerified {
            LinkRow("Verified", value: "Yes", chevron: false) {}.allowsHitTesting(false)
        } else {
            LinkRow("Verify your email", value: linkSent ? "Link sent" : nil, ink: .accent, chevron: false) {
                Task { await sendVerification() }
            }
        }
    }

    @ViewBuilder private func appleRow(_ details: AccountDetails) -> some View {
        if details.hasApple {
            LinkRow("Sign in with Apple", value: "On", chevron: false) {}.allowsHitTesting(false)
        } else {
            LinkRow("Add Sign in with Apple", chevron: false) { Task { await linkApple(proved: false) } }
        }
    }

    // MARK: Inner pages

    private var namePage: some View {
        FlowPage(
            "Your name", back: { stage = .page },
            primary: FlowAction(busy ? "Saving" : "Save", enabled: !busy) { Task { await saveName() } }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                KitField("Name", text: $name)
                    .accessibilityIdentifier("you.name")
                    .textContentType(.name)
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit { if !busy { Task { await saveName() } } }
                ProblemLine(text: problem)
            }
        }
        .onAppear { nameFocused = true }
    }

    private var units: some View {
        FlowPage("Units", back: { stage = .page }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([MassUnits.kilograms, .pounds], id: \.self) { unit in
                    ChoiceRow(unit == .pounds ? "Pounds" : "Kilograms", selected: settings.units == unit) {
                        let words = unit == .pounds ? "Weights in pounds." : "Weights in kilograms."
                        settings.set([.units: .name(unit.rawValue)], words: words, offerIn: journal)
                        stage = .page
                    }
                }
            }
        }
    }

    private var signOutQuestion: some View {
        FlowPage(
            "Sign out?", lead: "Unsent entries are sent first.", back: { stage = .page },
            primary: FlowAction(busy ? "Sending" : "Sign out", enabled: !busy) { signOut(discarding: false) }
        ) {
            ProblemLine(text: problem)
        }
    }

    private func unsyncedQuestion(_ count: Int) -> some View {
        FlowPage(
            count == 1 ? "Sign out and lose 1 change?" : "Sign out and lose \(count) changes?",
            back: { stage = .page },
            primary: FlowAction("Stay signed in") { stage = .page },
            secondary: FlowAction("Sign out and lose them", enabled: !busy, ink: .danger) { signOut(discarding: true) }
        ) {
            ProblemLine(text: problem)
        }
    }

    // MARK: Calls

    private func refresh() async {
        guard let account = app.account else { return }
        if details?.emailVerified == false { await app.checkEmailVerified() }
        if let next = await account.details() { details = next }
    }

    private func sendVerification() async {
        busy = true
        problem = nil
        let sent = await app.sendVerificationEmail()
        busy = false
        if sent { linkSent = true } else { problem = AccountWords.failure(.failed) }
    }

    private func saveName() async {
        guard let account = app.account else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true
        problem = nil
        let failure = await account.setName(trimmed.isEmpty ? nil : trimmed)
        busy = false
        if let words = AccountWords.failure(failure) {
            problem = words
            return
        }
        details?.name = trimmed.isEmpty ? nil : trimmed
        stage = .page
    }

    /// Proof is asked for at most once a link: a second refusal after proving shows as a failure.
    private func linkApple(proved: Bool) async {
        guard let account = app.account else { return }
        busy = true
        problem = nil
        defer { busy = false }
        switch await apple.request() {
        case .cancelled: return
        case .failed: problem = AccountWords.failure(.failed)
        case .signedIn(let credential):
            let failure = await account.linkApple(
                idToken: credential.idToken, rawNonce: credential.rawNonce, fullName: credential.fullName)
            switch failure {
            case nil: await refresh()
            case .needsProof where !proved:
                if let shown = await account.details() { stage = .proving(shown) }
            default: problem = AccountWords.linkApple(failure)
            }
        }
    }

    private func signOut(discarding: Bool) {
        busy = true
        problem = nil
        Task {
            let failure = await app.signOut(discardUnsynced: discarding)
            busy = false
            switch failure {
            case nil: break
            case .unsynced(let count): stage = .unsynced(count)
            case .failed: problem = "Couldn't sign out. Try again."
            }
        }
    }
}
