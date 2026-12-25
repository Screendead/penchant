import Engine
import Foundation
import Store
import SwiftUI

// M9's seams: the account page, delete account, export, App lock's device check and the diagnostics log. Each is a
// protocol here with a fake for previews and renders; `App/Live` holds the real ones.

// MARK: Account

/// The signed-in account as Settings › You shows it.
struct AccountDetails: Hashable, Sendable {
    var name: String?
    var email: String?
    var emailVerified: Bool
    /// Sign in with Apple is linked. Deleting such an account always proves identity with Apple, whatever else it
    /// has: Apple requires its token revoked, and only a fresh sign-in gives the one-use code that revokes it.
    var hasApple: Bool
    var hasPassword: Bool
}

/// Why an account change failed, as a code the page words. Never the SDK's message, and never whether an account
/// exists for an email.
enum AccountFailure: Error, Equatable, Sendable {
    case wrongPassword, emailInUse, badEmail, weakPassword, offline, tooManyTries
    /// A fresh Sign in with Apple came back with an Apple ID that is not this account's.
    case wrongAppleID
    /// The sign-in is too old for this change: prove identity, then try again.
    case needsProof
    case cancelled, failed
}

/// How the person proves it is them before a change that needs it.
enum IdentityProof: Sendable {
    case password(String)
    /// A fresh Sign in with Apple. `authorizationCode` is one-use: it goes to `Backend.erase` and nowhere else,
    /// and is never stored.
    case apple(idToken: String, rawNonce: String, authorizationCode: String)
}

/// The account page's calls. All of it is UI-only: no action and no coach tool reaches these.
protocol AccountBackend: Sendable {
    /// Nil when nobody is signed in.
    func details() async -> AccountDetails?
    func setName(_ name: String?) async -> AccountFailure?
    /// Sends a link to the new address; the email changes once it is opened.
    func changeEmail(to email: String) async -> AccountFailure?
    func linkApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> AccountFailure?
    /// "Forgot password". The page says "If an account uses this email, a link is on its way" whatever happens,
    /// so this returns nothing.
    func sendPasswordReset(email: String) async
    func prove(_ proof: IdentityProof) async -> AccountFailure?

    /// An erase that began and has not finished, read with nobody signed in and no key (`EraseMark`).
    func pendingErase() -> EraseMark?
    /// Starts or resumes delete account (`EraseRun`). `source` is nil on a launch that resumes, when no journal is
    /// open. The stream ends after `.finished` or `.stopped`.
    func erase(_ source: (any JournalSource)?, uid: String, appleCode: String?) -> AsyncStream<EraseEvent>
    /// A launch with nobody signed in and a mark at its last step: clears this phone.
    func finishWipe() async
    /// True when the server says the signed-in account no longer exists: `finishWipe` then has this phone to clear.
    func leaveIfGone() async -> Bool
}

enum EraseEvent: Equatable, Sendable {
    case progress(EraseProgress)
    case finished
    case stopped(EraseFailure, removing: Bool)
}

/// The account page in previews and renders.
struct PreviewAccountBackend: AccountBackend {
    // Joined here so the source holds no address.
    var shown = AccountDetails(
        name: "Sam", email: ["sam", "example.com"].joined(separator: "@"), emailVerified: true, hasApple: false,
        hasPassword: true)
    var pending: EraseMark?
    var events: [EraseEvent] = [.progress(EraseProgress(step: .collections, collectionsDone: 9))]

    func details() async -> AccountDetails? { shown }
    func setName(_ name: String?) async -> AccountFailure? { nil }
    func changeEmail(to email: String) async -> AccountFailure? { nil }
    func linkApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> AccountFailure? { nil }
    func sendPasswordReset(email: String) async {}
    func prove(_ proof: IdentityProof) async -> AccountFailure? { nil }
    func pendingErase() -> EraseMark? { pending }
    func erase(_ source: (any JournalSource)?, uid: String, appleCode: String?) -> AsyncStream<EraseEvent> {
        AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }
    func finishWipe() async {}
    func leaveIfGone() async -> Bool { false }
}

// MARK: Export

/// Export my data (`data-sync-and-sealing.md` section 10): read from the server, each file written to disk as it
/// is produced, never from the cache.
protocol ExportSource: Sendable {
    /// Writes `ExportTable.files`, the note and the photos into a fresh temporary folder. Ends after `.ready` or
    /// `.failed`; a failure leaves no file behind.
    func export() -> AsyncStream<ExportEvent>
    /// Empties the folder once the share sheet has answered.
    func discard(_ files: [URL]) async
}

struct PreviewExport: ExportSource {
    var events: [ExportEvent] = [.writing(collection: "activities", file: 2, of: 5, documents: 1240, photos: 0)]
    func export() -> AsyncStream<ExportEvent> {
        AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }
    func discard(_ files: [URL]) async {}
}

// MARK: App lock

/// LocalAuthentication behind a seam: `.deviceOwnerAuthentication`, biometry if enrolled, else the passcode.
protocol DeviceOwnerAuthing: Sendable {
    /// False when the phone has no passcode.
    func canAsk() -> Bool
    /// Raises the system's sheet. False when refused or cancelled.
    func ask(reason: String) async -> Bool
    /// What the sheet asks for first, so the switch can name it.
    func deviceCheck() -> DeviceCheck
}

/// A phone whose check asks for `check`, passing every time unless told not to.
struct PreviewDeviceOwnerAuth: DeviceOwnerAuthing {
    var check: DeviceCheck = .faceID
    var passcodeSet = true
    var passes = true
    func canAsk() -> Bool { passcodeSet }
    func ask(reason: String) async -> Bool { passes }
    func deviceCheck() -> DeviceCheck { passcodeSet ? check : .passcode }
}

// MARK: Diagnostics

/// The event log and debug bundles (`history-and-settings.md` section 10). The log is `Store.DiagRings`, kept in a
/// sealed device file once the journal key loads and forgotten at sign-out and deletion.
protocol DiagnosticsLogging: Sendable {
    /// Routes `Diag.event` here. Called once at launch.
    func start()
    /// "What happened recently": the newest 200, in `area` when one is chosen.
    func recent(area: DiagArea?) async -> [DiagEvent]
    /// Writes a bundle to a temporary folder for the share sheet; nil when it could not be made. `.full` only
    /// from the page's own button, never from the coach.
    func bundle(_ scope: DiagScope, journal: JournalModel?) async -> URL?
    /// Empties the folder once the share sheet has answered.
    func discard(_ bundle: URL) async
    /// The open journal's sealed log file, once its key has loaded.
    func attach(_ file: SealedDeviceFile?)
    /// Sign-out and deletion.
    func forget() async
}

struct PreviewDiagnostics: DiagnosticsLogging {
    static let at = Date(timeIntervalSince1970: 1_797_066_720)
    var events: [DiagEvent] = [
        DiagEvent(at: at, code: .writeRejected, values: ["collection": .reason("activities"), "code": .reason("refusedByServer")]),
        DiagEvent(at: at.addingTimeInterval(-340), code: .coachTurnFailed, values: ["reason": .reason("offline")]),
        DiagEvent(at: at.addingTimeInterval(-4200), code: .healthSync, values: ["days": .int(7)]),
    ]
    func start() {}
    func recent(area: DiagArea?) async -> [DiagEvent] { events.filter { area == nil || $0.code.area == area } }
    func bundle(_ scope: DiagScope, journal: JournalModel?) async -> URL? { nil }
    func discard(_ bundle: URL) async {}
    func attach(_ file: SealedDeviceFile?) {}
    func forget() async {}
}

extension EnvironmentValues {
    @Entry var diagnostics: any DiagnosticsLogging = PreviewDiagnostics()
}
