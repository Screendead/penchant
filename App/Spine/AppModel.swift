import CoachPhone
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
    /// The one running session, outside every screen: a flow, a deep link or a notification never ends it.
    let sessionHost = SessionHost()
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
        /// Delete account is running, or began on an earlier launch and has not finished. Nothing else is shown,
        /// so a half-erased journal never opens.
        case erasing
    }

    private(set) var phase: Phase = .starting
    private(set) var person: Person?
    private(set) var journal: JournalModel?
    /// This sign-in's settings and conversation; set with `journal`.
    private(set) var settings: SettingsModel?
    private(set) var conversation: ConversationModel?
    /// Consent, allowance and the Claude client for the open journal.
    private(set) var coach: CoachCenter?
    /// Refused changes and the recovery key's state for the open journal; nil in previews.
    private(set) var accountFeed: AccountFeed?
    /// Writes the App Group snapshot and the Watch's context while a journal is open.
    @ObservationIgnored private(set) var surfaces: SurfaceFeed?
    @ObservationIgnored private var midnights: Task<Void, Never>?
    let navigator = Navigator()
    /// M6's kept report, marked dates and calls: one per signed-in person, replaced when the journal closes.
    private(set) var patterns = PatternsModel()
    let services: Services
    /// Above the root from the first frame.
    let appLock: AppLockModel

    @ObservationIgnored private let backend: any Backend
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored private let timeZone: TimeZone
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var source: (any JournalSource)?
    @ObservationIgnored private var record: KeyRecord?
    @ObservationIgnored private var eraseCode: String?
    /// Held while an erase runs, since the person becomes nil at its account step and the run still has the phone
    /// to clear.
    @ObservationIgnored private var erasingUID: String?
    private var wiping = false
    /// The account this phone was signed in to was deleted on another one; said until someone signs in.
    private(set) var deletedElsewhere = false
    @ObservationIgnored private var peopleTask: Task<Void, Never>?
    @ObservationIgnored private var keyTask: Task<Void, Never>?

    init(
        backend: any Backend, services: Services = .preview, clock: @escaping @Sendable () -> Date = Date.init,
        timeZone: TimeZone = .current, defaults: UserDefaults = .standard
    ) {
        self.backend = backend
        self.services = services
        appLock = AppLockModel(store: services.appLockStore, auth: services.deviceOwner, clock: clock)
        self.clock = clock
        self.timeZone = timeZone
        self.defaults = defaults
        // The first screens wear the look of whoever is signed in here, before Firebase says who that is.
        settings = defaults.string(forKey: Self.lastPersonKey).map { SettingsModel(uid: $0, defaults: defaults) }
    }

    /// A session held in one phase, for previews and renders.
    convenience init(preview phase: Phase, journal: JournalModel?) {
        self.init(backend: PreviewBackend())
        settings = nil
        self.phase = phase
        self.journal = journal
        if let journal {
            let settings = SettingsModel(uid: journal.uid, defaults: nil)
            self.settings = settings
            let conversation = ConversationModel(journal: journal, settings: settings, navigator: navigator)
            self.conversation = conversation
            let coach = CoachCenter(
                journal: journal, transport: services.coach, reach: services.reach,
                consent: DeviceConsentStore(uid: journal.uid, defaults: nil))
            self.coach = coach
            conversation.coach = coach
            MoodVocabulary.shared.install(on: journal)
            sessionHost.attach(journal, workouts: services.workouts, watch: services.watchWorkouts, notifier: services.notifier)
        }
    }

    func start() {
        guard peopleTask == nil else { return }
        services.diagnostics.start()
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
        // Shut before the folder goes, so a write finishing during sign-out cannot make it again.
        let open = journal
        open?.shutDeviceFiles()
        // The journal's list empties as its cache is cleared, which is no delete.
        open?.habitHealth?.stop()
        let failure = await backend.signOut(source, discardUnsynced: discardUnsynced)
        if failure != nil, journal === open {
            open?.reopenDeviceFiles()
            open?.habitHealth?.start()
        }
        return failure
    }

    // MARK: The account

    /// The account page's calls; nil in a build that cannot change the account.
    var account: (any AccountBackend)? { backend.account }

    /// Export my data for the open journal; nil where it cannot be made.
    var exports: (any ExportSource)? { source?.exports }

    /// Identity is proved and the person confirmed: from here the window shows only the erase. `appleCode` is held
    /// in memory for the one run that uses it.
    func beginErase(appleCode: String?) {
        eraseCode = appleCode
        erasingUID = person?.uid
        navigator.home()
        // Nothing may write once the sweep starts: a document landing after its collection was swept would outlive
        // its owner.
        midnights?.cancel()
        midnights = nil
        surfaces?.stop()
        surfaces = nil
        // The conversation's helpers hold it and the coach weakly, so dropping both stops a waiting or kept message
        // sending and its thread document being written.
        conversation?.stop()
        conversation = nil
        coach = nil
        patterns = PatternsModel(calendar: LiveCalendar())
        // Paused, so nothing sounds over the erase, and kept: one that stops before anything goes gives it back.
        if sessionHost.run?.paused == false { sessionHost.apply(.pause) }
        sessionHost.refusesSaves = true
        journal?.shutDeviceFiles()
        // What is in Health stays there: the sweep must not be followed into it.
        journal?.habitHealth?.stop()
        phase = .erasing
    }

    /// A proof given again for an erase that stopped at the account: its code is revoked on the next run.
    func proveForErase(appleCode: String?) { eraseCode = appleCode }

    /// Runs or resumes the erase. When it finishes the account is gone and the session ends by itself.
    func runErase() -> AsyncStream<EraseEvent> {
        guard let uid = erasingUID ?? person?.uid, let account = backend.account else { return AsyncStream { $0.finish() } }
        defer { eraseCode = nil }
        return account.erase(source, uid: uid, appleCode: eraseCode)
    }

    /// Something is going now, so a session on the clock goes too, its workout with it.
    func eraseUnderWay() {
        guard sessionHost.run != nil else { return }
        Task { await sessionHost.end(save: false) }
    }

    /// The run answered `.finished`, and the person has read it: the account and this phone's copy are gone.
    func eraseFinished() {
        appLock.forgetIfCleared()
        erasingUID = nil
        settings = nil
        if person == nil { phase = .signedOut }
    }

    /// An erase stopped and nobody is signed in, as when the password was changed elsewhere: signing in to the same
    /// account goes on with it.
    func signInToFinishErase() {
        erasingUID = nil
        settings = nil
        phase = .signedOut
    }

    /// Nobody is signed in and an erase has more to do on the server. One with only this phone left needs no sign-in.
    var eraseNeedsSignIn: Bool {
        guard person == nil, let mark = backend.account?.pendingErase() else { return false }
        return mark.next != .device
    }

    /// For the sign-in page: an erase waits for its account.
    var eraseOwed: Bool { phase == .signedOut && !wiping && eraseNeedsSignIn }

    /// The erase stopped before anything was removed: back to the journal.
    func abandonErase() {
        guard phase == .erasing, let journal, backend.account?.pendingErase() == nil else { return }
        erasingUID = nil
        sessionHost.refusesSaves = false
        journal.reopenDeviceFiles()
        journal.habitHealth?.start()
        patterns = PatternsModel(records: JournalLookBackRecords(journal: journal), calendar: LiveCalendar())
        if let settings, let source, let person {
            let conversation = talk(journal, source, settings, uid: person.uid)
            let feed = SurfaceFeed(journal: journal, settings: settings, watch: services.watch)
            surfaces = feed
            feed.start()
            midnights = RecordKeeper.midnights(journal, conversation)
        }
        phase = .ready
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
        enterShell()
    }

    /// Ends first run, keeping what the person chose to track on this phone for this sign-in.
    func finishFirstRun(areas: Set<TrackArea>) {
        guard let person else { return }
        defaults.set(areas.map(\.rawValue).sorted(), forKey: Self.areasKey(person.uid))
        journal?.picked = areas
        finishFirstRun()
    }

    /// What the person chose in first run; nil when they never chose here.
    var trackedAreas: Set<TrackArea>? {
        guard let person, let raw = defaults.stringArray(forKey: Self.areasKey(person.uid)) else { return nil }
        return Set(raw.compactMap(TrackArea.init(rawValue:)))
    }

    /// The bar's Today: closes every page and flow and shows today.
    func home() {
        navigator.flow = nil
        navigator.show(.today)
        journal?.showToday()
    }

    /// How long the launch rule waits for the records and the account to answer before deciding without them.
    static let launchPatience: Duration = .seconds(3)

    /// The launch rule (Jack, 2026-12-21): Today, with the walk-through over it when a Need is due. Runs once each
    /// time the shell appears for a sign-in. Today shows at once; the walk-through follows once the urges, check-ins
    /// and account have loaded, unless the person has moved on.
    private func enterShell() {
        navigator.show(.today)
        guard let model = journal else { return }
        let feed = accountFeed
        Task { [weak self] in
            await Self.settled(model, feed, checksIn: self?.settings.map { $0.checkInPace != .off } ?? false)
            guard let self, self.journal === model, self.phase == .ready, self.navigator.flow == nil,
                self.navigator.path.isEmpty, self.navigator.place == .today, self.navigator.coach == nil,
                model.opensInWalkThrough, !model.answerable(model.walkThrough, feed).isEmpty
            else { return }
            self.navigator.start(.needs)
        }
    }

    /// Returns once the records and the feed have answered, or after `launchPatience`: offline, the key record
    /// never answers.
    private static func settled(_ model: JournalModel, _ feed: AccountFeed?, checksIn: Bool) async {
        let deadline = ContinuousClock.now + launchPatience
        while ContinuousClock.now < deadline {
            let recordsIn = StoreCollection.allCases.allSatisfy { !$0.listened || model.records[$0] != nil }
            let accountIn = feed.map { $0.keyKnown && $0.refusedKnown } ?? true
            // A check-in waiting is the first question; its moments are read a moment after the shell appears.
            let checksKnown = !checksIn || model.checkInFacts != nil
            if recordsIn && accountIn && checksKnown { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    // MARK: Verify email

    /// The verify-email Need's "Send the link again".
    func sendVerificationEmail() async -> Bool { await backend.sendVerificationEmail() }

    /// Asks the server whether the email is verified now; the Need clears when it is.
    @discardableResult
    func checkEmailVerified() async -> Bool {
        guard let next = await backend.reloadPerson(), next.uid == person?.uid else { return person?.emailVerified ?? false }
        person = next
        journal?.account.emailVerified = next.emailVerified
        return next.emailVerified
    }

    // MARK: State

    private static let lastPersonKey = "lastPerson"
    private static func firstRunKey(_ uid: String) -> String { "firstRunDone.\(uid)" }
    private static func areasKey(_ uid: String) -> String { "trackedAreas.\(uid)" }

    private func changed(to next: Person?) {
        if let next, next.uid == person?.uid {
            person = next
            journal?.account.emailVerified = next.emailVerified
            return
        }
        keyTask?.cancel()
        closeJournal()
        record = nil
        person = next
        guard let next else {
            // Sign-out and deletion both forget the event log.
            let diagnostics = services.diagnostics
            Task { await diagnostics.forget() }
            // A running erase clears the phone itself and ends the phase with `eraseFinished`; only a launch that
            // finds the account already gone finishes the wipe here.
            if erasingUID != nil { return }
            defaults.removeObject(forKey: Self.lastPersonKey)
            phase = .signedOut
            finishWipe()
            return
        }
        deletedElsewhere = false
        // Before the key is asked for: an erase that began must finish, and its journal must not open.
        if backend.account?.pendingErase()?.uid == next.uid {
            erasingUID = next.uid
            settings = SettingsModel(uid: next.uid, defaults: defaults)
            phase = .erasing
            return
        }
        OldApp(defaults: defaults).takeSettings(next.uid)
        settings = SettingsModel(uid: next.uid, defaults: defaults)
        defaults.set(next.uid, forKey: Self.lastPersonKey)
        phase = .waitingForKey
        watchKey(uid: next.uid, confirmed: false)
    }

    private func finishWipe() {
        guard !wiping, let account = backend.account else { return }
        wiping = true
        Task {
            await account.finishWipe()
            appLock.forgetIfCleared()
            wiping = false
        }
    }

    /// Asked at each launch and return: Firebase tells a phone nothing when another deletes the account, and a journal
    /// left open would go on writing to a deleted one until its sign-in ran out.
    private func leaveIfGone() {
        guard phase != .erasing, let uid = person?.uid, let account = backend.account else { return }
        Task {
            guard await account.leaveIfGone() else { return }
            deletedElsewhere = true
            if person?.uid == uid { changed(to: nil) } else { finishWipe() }
        }
    }

    /// Lets go of the open journal and everything reading or writing it.
    private func closeJournal() {
        surfaces?.stop()
        surfaces = nil
        midnights?.cancel()
        midnights = nil
        journal?.habitHealth?.stop()
        journal?.close()
        journal = nil
        // Its look stays on the erase's pages, whose last one shows after the account has gone.
        if erasingUID == nil { settings = nil }
        conversation?.stop()
        conversation = nil
        coach = nil
        accountFeed = nil
        patterns = PatternsModel(calendar: LiveCalendar())
        source = nil
        navigator.home()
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
            // The journal opened on the key that was here; the server names another. Nothing more may be sealed under
            // the wrong one.
            if journal != nil { closeJournal() }
            self.record = record
            phase = .needsRecoveryKey(otherKeyHere: otherKeyHere)
        case .secondAccount: phase = .secondAccount
        case .unknown: phase = .waitingForKey
        }
    }

    /// The app came to the foreground: Health and the surfaces catch up with what changed while it was away.
    func foregrounded() {
        leaveIfGone()
        guard phase != .erasing, let journal, journal.loaded else { return }
        surfaces?.write()
        let health = services.health, files = journal.healthFiles
        Task { await health.refresh(files) }
        let conversation = conversation
        Task {
            await RecordKeeper.keep(journal, conversation)
            if let conversation, let coach { await CoachOpens.open(conversation, coach) { self.sessionHost.run != nil } }
        }
    }

    /// The conversation and the coach for an open journal, with everything that sends or writes for them.
    private func talk(
        _ model: JournalModel, _ source: any JournalSource, _ settings: SettingsModel, uid: String
    ) -> ConversationModel {
        let conversation = ConversationModel(journal: model, settings: settings, navigator: navigator)
        self.conversation = conversation
        let backend = backend
        let onPhone = DeviceConsentStore(uid: uid, defaults: defaults)
        let coach = CoachCenter(
            journal: model, transport: services.coach, reach: services.reach,
            consent: source.consentStore(over: onPhone) ?? onPhone,
            refreshToken: { await backend.reloadPerson() != nil })
        self.coach = coach
        conversation.coach = coach
        ReplyReady.attach(conversation, notifier: services.notifier)
        // Before WaitingSends, so the messages kept at the last close are back with the allowance's time.
        ThreadStore.attach(conversation, model)
        WaitingSends.attach(conversation, coach)
        KeptSends.attach(conversation)
        HabitNames.attach(model, coach)
        TypedDinnerFiller.attach(model, coach)
        PlanTurn.attach(conversation, coach)
        CoachOpens.attach(conversation, coach) { [weak self] in self?.sessionHost.run != nil }
        coach.session = SessionCoach(context: conversation.context, coach: coach)
        sessionHost.coach = coach.session
        return conversation
    }

    private func open(uid: String, key: StoredKey) {
        guard journal == nil, person?.uid == uid, let source = try? backend.open(uid: uid, key: key) else { return }
        let old = OldApp(defaults: defaults)
        let model = JournalModel(source: source, clock: clock, timeZone: timeZone)
        model.picked = trackedAreas
        model.defaults = defaults
        model.moodSwitched = defaults.object(forKey: JournalModel.moodKey(uid)) as? Bool
        model.urgeFollowUps = Set(defaults.stringArray(forKey: JournalModel.followUpsKey(uid)) ?? [])
        model.readBackupDates()
        old.takeHealth(model)
        old.takeLetters(model)
        model.notifier = services.notifier
        model.habitHealth = HabitHealth(journal: model, writer: services.healthWriter, defaults: defaults)
        services.diagnostics.attach(model.deviceFile(.diagEvents))
        MoodVocabulary.shared.install(on: model)
        self.source = source
        journal = model
        patterns = PatternsModel(records: JournalLookBackRecords(journal: model), calendar: LiveCalendar())
        accountFeed = AccountFeed(source: source, journal: model)
        model.account.emailVerified = person?.emailVerified ?? true
        let settings = settings ?? SettingsModel(uid: uid, defaults: defaults)
        self.settings = settings
        let conversation = talk(model, source, settings, uid: uid)
        ScreenTimeSealing.attach(model, services.screenTime)
        let link = services.watch
        sessionHost.attach(
            model, workouts: services.workouts, watch: services.watchWorkouts, notifier: services.notifier,
            watchStatus: { await link.status() })
        services.crash.setEnabled(settings.isOn(.crashReports))
        let health = services.health, files = model.healthFiles
        model.healthWorkouts = { since in await health.workouts(since: since, in: files) }
        model.healthHeart = { from, to, seconds in await health.heart(from: from, to: to, every: seconds, in: files) }
        SessionHeartFill.attach(model)
        TrainingPrefs.attach(model, settings, defaults: defaults)
        let feed = SurfaceFeed(journal: model, settings: settings, watch: services.watch)
        surfaces = feed
        phase = .starting
        Task {
            await model.firstLoad()
            guard journal === model else { return }
            feed.start()
            model.habitHealth?.start()
            Task { await RecordKeeper.keep(model, conversation) }
            midnights = RecordKeeper.midnights(model, conversation)
            Task {
                await old.takeQueue(model, from: SurfaceHost.shared.files.directory)
                await old.takeGuesses(model)
                await SurfaceHost.shared.drainHandoff()
            }
            Task {
                await health.refresh(files)
                await health.observe(files)
            }
            if defaults.bool(forKey: Self.firstRunKey(uid)) {
                phase = .ready
                enterShell()
                return
            }
            // First run is decided only on habits the server confirmed, so a returning person on a new phone whose
            // cache is still empty is never shown it.
            await model.habitsSettled()
            guard journal === model else { return }
            phase = model.habits.isEmpty ? .firstRun : .ready
            if phase == .ready { enterShell() }
        }
    }
}
