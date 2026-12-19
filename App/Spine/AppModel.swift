import Foundation
import Observation
import Store

/// What typing a recovery key did.
enum UnlockResult: Equatable {
    case opened
    /// Well formed, but not this journal's key.
    case wrongKey
    /// Not a recovery key as typed; the parse says where.
    case unreadable(RecoveryKeyParse)
    case failed
}

/// What first run's "What do you want to track?" offers.
enum TrackArea: String, CaseIterable, Sendable {
    case habits, food, training, mood
}

/// The session: who is signed in, whether their journal key is here, and the journal once it is open.
@MainActor @Observable final class AppModel {
    enum Phase: Equatable {
        case starting
        case signedOut
        /// Signed in; the key has not arrived and the server has not answered.
        case waitingForKey
        /// The journal's key is not on this phone. `otherKeyHere`: a different key for this sign-in is.
        case needsRecoveryKey(otherKeyHere: Bool)
        /// This sign-in has no journal, and this phone holds another sign-in's.
        case secondAccount
        case firstRun
        case ready
    }

    private(set) var phase: Phase = .starting
    private(set) var person: Person?
    private(set) var journal: JournalModel?
    let navigator = Navigator()

    @ObservationIgnored private let backend: any Backend
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored private let timeZone: TimeZone
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var source: (any JournalSource)?
    @ObservationIgnored private var record: KeyRecord?
    @ObservationIgnored private var peopleTask: Task<Void, Never>?
    @ObservationIgnored private var keyTask: Task<Void, Never>?

    init(
        backend: any Backend, clock: @escaping @Sendable () -> Date = Date.init, timeZone: TimeZone = .current,
        defaults: UserDefaults = .standard
    ) {
        self.backend = backend
        self.clock = clock
        self.timeZone = timeZone
        self.defaults = defaults
    }

    /// A session held in one phase, for previews and renders.
    convenience init(preview phase: Phase, journal: JournalModel?) {
        self.init(backend: PreviewBackend())
        self.phase = phase
        self.journal = journal
    }

    func start() {
        guard peopleTask == nil else { return }
        peopleTask = Task { [weak self, backend] in
            for await person in backend.people() { self?.changed(to: person) }
        }
        #if DEBUG
            if backend is LiveBackend { DebugWalk.start(self) }
        #endif
    }

    // MARK: Sign-in

    func signIn(email: String, password: String) async -> SignInFailure? {
        await backend.signIn(email: email, password: password)
    }

    func createAccount(email: String, password: String) async -> SignInFailure? {
        await backend.createAccount(email: email, password: password)
    }

    /// Apple's identity token and the raw nonce whose SHA-256 the request carried.
    func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> SignInFailure? {
        await backend.signInWithApple(idToken: idToken, rawNonce: rawNonce, fullName: fullName)
    }

    /// Signs out. `.unsynced` means changes would be lost: ask, then call again with `discardUnsynced`.
    func signOut(discardUnsynced: Bool = false) async -> SignOutFailure? {
        await backend.signOut(source, discardUnsynced: discardUnsynced)
    }

    // MARK: The journal key

    func unlock(recoveryKeyText text: String) -> UnlockResult {
        guard let person, let record else { return .failed }
        let parsed = RecoveryKeyText.parse(text)
        guard case .ok(let bytes) = parsed, let key = try? RecoveryKey(bytes) else { return .unreadable(parsed) }
        do {
            guard let stored = try backend.unlock(uid: person.uid, record: record, recoveryKey: key) else {
                return .wrongKey
            }
            open(uid: person.uid, key: stored)
            return .opened
        } catch {
            return .failed
        }
    }

    /// "Start a new journal", from the recovery key page. False when it could not be done.
    func startNewJournal() async -> Bool {
        guard let person, let record else { return false }
        guard let stored = try? await backend.startNewJournal(uid: person.uid, replacing: record) else { return false }
        open(uid: person.uid, key: stored)
        return true
    }

    /// The second-account warning's "open a new, empty journal".
    func openEmptyJournal() {
        guard let person else { return }
        phase = .waitingForKey
        watchKey(uid: person.uid, confirmed: true)
    }

    func finishFirstRun() {
        guard let person else { return }
        defaults.set(true, forKey: Self.firstRunKey(person.uid))
        phase = .ready
    }

    /// Ends first run, keeping what the person chose to track on this phone for this sign-in.
    func finishFirstRun(areas: Set<TrackArea>) {
        guard let person else { return }
        defaults.set(areas.map(\.rawValue).sorted(), forKey: Self.areasKey(person.uid))
        finishFirstRun()
    }

    /// What the person chose in first run; nil when they never chose here.
    var trackedAreas: Set<TrackArea>? {
        guard let person, let raw = defaults.stringArray(forKey: Self.areasKey(person.uid)) else { return nil }
        return Set(raw.compactMap(TrackArea.init(rawValue:)))
    }

    /// The bar's Today: closes every page and flow and shows today.
    func home() {
        navigator.home()
        journal?.showToday()
    }

    // MARK: State

    private static func firstRunKey(_ uid: String) -> String { "firstRunDone.\(uid)" }
    private static func areasKey(_ uid: String) -> String { "trackedAreas.\(uid)" }

    private func changed(to next: Person?) {
        if let next, next.uid == person?.uid {
            person = next
            return
        }
        keyTask?.cancel()
        journal?.close()
        journal = nil
        source = nil
        record = nil
        person = next
        navigator.home()
        guard let next else {
            phase = .signedOut
            return
        }
        phase = .waitingForKey
        watchKey(uid: next.uid, confirmed: false)
    }

    private func watchKey(uid: String, confirmed: Bool) {
        keyTask?.cancel()
        keyTask = Task { [weak self, backend] in
            for await state in backend.keyStates(uid: uid, newJournalConfirmed: confirmed) {
                guard !Task.isCancelled else { return }
                self?.keyChanged(state, uid: uid)
            }
        }
    }

    private func keyChanged(_ state: KeyState, uid: String) {
        switch state {
        case .ready(let key): open(uid: uid, key: key)
        case .needsRecovery(let record, let otherKeyHere):
            self.record = record
            phase = .needsRecoveryKey(otherKeyHere: otherKeyHere)
        case .secondAccount: phase = .secondAccount
        case .unknown: phase = .waitingForKey
        }
    }

    private func open(uid: String, key: StoredKey) {
        guard journal == nil, person?.uid == uid, let source = try? backend.open(uid: uid, key: key) else { return }
        let model = JournalModel(source: source, clock: clock, timeZone: timeZone)
        self.source = source
        journal = model
        phase = .starting
        Task {
            await model.firstLoad()
            guard journal === model else { return }
            if defaults.bool(forKey: Self.firstRunKey(uid)) {
                phase = .ready
                return
            }
            // First run is decided only on habits the server confirmed, so a returning person on a new phone whose
            // cache is still empty is never shown it.
            await model.habitsSettled()
            guard journal === model else { return }
            phase = model.habits.isEmpty ? .firstRun : .ready
        }
    }
}
