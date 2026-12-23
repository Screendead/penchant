import Foundation
import HealthKit
import WatchConnectivity
import Wire

/// The iPhone's end of the Watch's workout channel. The Watch owns the workout and mirrors its session here; this
/// holds the mirrored session, hands the Watch's messages to the session engine and the engine's to the Watch. The
/// frozen phone's behaviour and wire (`LiveWorkoutChannel.swift` on master), so a frozen Watch still meets it.
///
/// Out of `send`: `begin` asks HealthKit to open the Watch app and answers whether it opened within 25 s; `cue`,
/// `end` and `clear` go to the Watch; a `command` of pause or resume acts on the mirrored session, which the frozen
/// Watch obeys. Into `messages()`: the Watch's `v`, `c`, `stop`, `e` and `m` as sent, this link's own `s` whenever its
/// state changes, and `f` with `why` one of `LiveEvent.Problem`'s words when a start fails. One listener.
final class PhoneWorkoutLink: WatchWorkoutLinking, @unchecked Sendable {
    init() {
        Task { @MainActor in LiveMirror.shared.listen() }
    }

    func push(_ today: TrainToday) async { await LiveMirror.shared.publish(today) }
    func send(_ message: LiveMessage) async -> Bool { await LiveMirror.shared.send(message) }
    func messages() -> AsyncStream<LiveMessage> { LiveMirror.events }
}

@MainActor final class LiveMirror: NSObject {
    static let shared = LiveMirror()

    /// An hour of readings at one every 5 s, held until the engine listens.
    nonisolated static let (events, sink) = AsyncStream.makeStream(
        of: LiveMessage.self, bufferingPolicy: .bufferingNewest(720))
    /// Posted when today's sessions change, so `PhoneWatchLink` sends the context again.
    nonisolated static let trainChanged = Notification.Name("penchant.watch.train")

    /// How long a start waits for the Watch app to open; `startWatchApp`'s answer never comes with the Watch off.
    private static let answerWait: Duration = .seconds(25)
    /// How long a start the Watch app opened for waits for its session to be mirrored back.
    private static let startWait: Duration = .seconds(30)

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var state = "idle"
    private var id: String?
    private var t0: Double?
    private var by: String?
    private var told: LiveMessage?
    /// What the engine last asked the Watch to show, sent again to each new mirrored session: the link drops and
    /// returns with a new session object.
    private var begin: Data?
    private var cue: Data?
    private var ending: Data?
    private var deadline: Task<Void, Never>?
    private var pending: CheckedContinuation<Bool, Never>?
    /// When the last workout heard to have ended did, by the Watch's clock: its end arrives by both roads.
    private var endedAt: Double?
    /// The session a start that gave up waiting asked for: the Watch may still run it, and say so later.
    private var askedFor: String?

    func listen() {
        store.workoutSessionMirroringStartHandler = { session in
            let box = MirroredBox(session: session)
            Task { @MainActor in LiveMirror.shared.took(box.session) }
        }
    }

    /// Kept in the App Group under the frozen phone's key, so a launch in the background still sends it.
    func publish(_ today: TrainToday) {
        let defaults = UserDefaults(suiteName: AppGroup.id)
        if today.sessions.isEmpty || TrainToday(data: today.data) == nil {
            defaults?.removeObject(forKey: TrainToday.groupKey)
        } else {
            defaults?.set(today.data, forKey: TrainToday.groupKey)
        }
        NotificationCenter.default.post(name: Self.trainChanged, object: nil)
    }

    /// Today's sessions as last published, for the context.
    nonisolated static var published: TrainToday? {
        UserDefaults(suiteName: AppGroup.id)?.data(forKey: TrainToday.groupKey).flatMap(TrainToday.init(data:))
    }

    func send(_ message: LiveMessage) async -> Bool {
        switch message.kindRead {
        case .begin:
            guard let id = message.id else { return false }
            return await start(id: id, begin: message)
        case .cue:
            let data = message.data
            cue = data
            mirror(data)
            // And by the second road, for when the mirror is down: the Watch keeps the newer of the two.
            let watch = WCSession.default
            let reached = WCSession.isSupported() && watch.activationState == .activated && watch.isReachable
            if reached { watch.sendMessage([LiveMessage.cueKey: data], replyHandler: nil, errorHandler: nil) }
            return session != nil || reached
        case .end:
            end(message)
            return true
        case .clear, .hello:
            mirror(message.data)
            return session != nil
        case .command:
            guard let session else { return false }
            switch message.command {
            case .pause: session.pause()
            case .resume: session.resume()
            default: return false
            }
            return true
        default:
            return false
        }
    }

    // MARK: Starting

    private func start(id: String, begin message: LiveMessage) async -> Bool {
        if self.id == id, session != nil, ["starting", "running", "paused"].contains(state) { return true }
        answer(false)
        begin = message.data
        cue = nil
        ending = nil
        self.id = id
        t0 = nil
        by = "phone"
        state = "starting"
        tell()
        let planned = Self.published?.sessions.first { $0.id == id }
        let activity = TrainActivity(
            kind: message.kind ?? planned?.kind ?? "easy", activity: message.activity ?? planned?.activity)
        return await withCheckedContinuation { continuation in
            pending = continuation
            arm(Self.answerWait, for: id) { $0.answer(false, why: "noAnswer") }
            Task { await launch(activity, id: id) }
        }
    }

    private func launch(_ activity: TrainActivity, id: String) async {
        let allowed = await authorised()
        guard self.id == id, state == "starting", pending != nil else { return }
        guard allowed else { return answer(false, why: "phoneHealth") }
        let configuration = HKWorkoutConfiguration(activity)
        let launched = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            store.startWatchApp(with: configuration) { ok, _ in c.resume(returning: ok) }
        }
        guard self.id == id, state == "starting", pending != nil else { return }
        guard launched else { return answer(false, why: "notLaunched") }
        answer(true)
        // The start handler is known not to fire on some pairs.
        arm(Self.startWait, for: id) { $0.gaveUp("noAnswer") }
    }

    /// The sheet shows only while a type of this set was never put to the person; the Watch asks the same.
    private func authorised() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let workouts = HKObjectType.workoutType()
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
        let status = await withCheckedContinuation { (c: CheckedContinuation<HKAuthorizationRequestStatus, Never>) in
            store.getRequestStatusForAuthorization(toShare: [workouts], read: read) { status, _ in
                c.resume(returning: status)
            }
        }
        if status == .shouldRequest {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                store.requestAuthorization(toShare: [workouts], read: read) { _, _ in c.resume() }
            }
        }
        return store.authorizationStatus(for: workouts) == .sharingAuthorized
    }

    /// Settles the start the engine waits on, once; a reason also gives up the start.
    private func answer(_ opened: Bool, why: String? = nil) {
        let waiting = pending
        pending = nil
        waiting?.resume(returning: opened)
        if let why { gaveUp(why) }
    }

    private func arm(_ wait: Duration, for id: String, _ then: @escaping @MainActor (LiveMirror) -> Void) {
        deadline?.cancel()
        deadline = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self, self.id == id, self.state == "starting", self.session == nil else {
                return
            }
            then(self)
        }
    }

    /// Only a start the Watch never answered may still run there, and say so later.
    private func gaveUp(_ why: String) {
        deadline?.cancel()
        deadline = nil
        begin = nil
        cue = nil
        askedFor = why == "noAnswer" ? id : nil
        id = nil
        by = nil
        state = "idle"
        var failed = LiveMessage(.failed)
        failed.why = why
        failed.at = Date().timeIntervalSince1970
        Self.sink.yield(failed)
        tell()
    }

    private func end(_ message: LiveMessage) {
        begin = nil
        cue = nil
        deadline?.cancel()
        answer(false)
        if let session {
            mirror(message.data)
            // The Watch saves and ends once its session has stopped; this stops it even if the message is lost.
            session.stopActivity(with: Date())
        } else if state == "starting" {
            id = nil
            by = nil
            state = "idle"
            tell()
        }
        // With the link down the Watch is told when it returns.
        if ["running", "paused"].contains(state) { ending = message.data }
    }

    // MARK: From the Watch

    /// The Watch's word that a start asked from here could not begin there.
    func failed(_ data: Data) {
        guard let message = LiveMessage(data: data), message.kindRead == .failed,
            // The Watch's id is a guess from today's list, so it is not compared.
            state == "starting", by == "phone", session == nil,
            let at = message.at, abs(Date().timeIntervalSince1970 - at) < 120
        else { return }
        answer(false, why: message.why == "health" ? "watchHealth" : "watchFailed")
    }

    /// The Watch's end by WatchConnectivity: it arrives even when the mirror was down at the end.
    func ended(_ data: Data) {
        guard let message = LiveMessage(data: data), message.kindRead == .ended,
            // Late word of an earlier workout says nothing about this one.
            let at = message.at, at > endedAt ?? 0, ["idle", "ended"].contains(state) || message.id == id
        else { return }
        took(message)
    }

    /// A mark, or the Watch's state with no mirror, by WatchConnectivity.
    func marked(_ data: Data) {
        guard var message = LiveMessage(data: data), message.id == nil || id == nil || message.id == id else { return }
        switch message.kindRead {
        case .mark:
            took(message)
        case .state:
            // The Watch runs the workout with no mirror here: the engine still hears it and keeps sending cues.
            deadline?.cancel()
            answer(true)
            if message.id == nil, id == nil, let asked = askedFor { message.id = asked }
            took(message)
        default:
            break
        }
    }

    /// A mirrored session from the Watch: the first of a workout, or the next after the link dropped.
    private func took(_ mirrored: HKWorkoutSession) {
        session = mirrored
        mirrored.delegate = self
        deadline?.cancel()
        deadline = nil
        answer(true)
        if let word = Self.word(mirrored.state) {
            state = word
        } else if [.notStarted, .prepared].contains(mirrored.state), state == "idle" || state == "ended" {
            // A workout the wrist started: whose it is comes in its first message.
            if begin == nil {
                id = nil
                t0 = nil
                by = nil
            }
            state = "starting"
        }
        mirror(LiveMessage(.hello).data)
        if let begin { mirror(begin) }
        if let cue { mirror(cue) }
        if let ending {
            mirror(ending)
            mirrored.stopActivity(with: Date())
        }
        tell()
    }

    private func took(_ message: LiveMessage) {
        if message.by == "watch", begin != nil, message.id != id {
            // The wrist started another session than the one asked for here.
            begin = nil
            cue = nil
        }
        if let id = message.id, id != self.id {
            self.id = id
            t0 = nil
        }
        if let t0 = message.t0 { self.t0 = t0 }
        if let by = message.by { self.by = by }
        if let word = message.st, ["starting", "running", "paused", "ended"].contains(word) { state = word }
        switch message.kindRead {
        case .mark:
            guard let at = message.at, Date().timeIntervalSince1970 - at < 20 else { return }
            Self.sink.yield(message)
        case .vitals, .command, .stop:
            tell()
            Self.sink.yield(message)
        case .ended:
            state = "ended"
            begin = nil
            cue = nil
            ending = nil
            deadline?.cancel()
            guard message.at == nil || message.at != endedAt else { return tell() }
            endedAt = message.at
            Self.sink.yield(message)
            tell()
        default:
            tell()
        }
    }

    /// The link's own state, sent when anything in it changed.
    private func tell() {
        var now = LiveMessage(.state)
        now.st = state
        now.id = id
        now.t0 = t0
        now.by = by
        guard now != told else { return }
        told = now
        Self.sink.yield(now)
    }

    private func mirror(_ data: Data) {
        session?.sendToRemoteWorkoutSession(data: data) { _, _ in }
    }

    /// A stopped session is not yet an ended workout: the Watch saves it first and says how.
    private static func word(_ state: HKWorkoutSessionState) -> String? {
        switch state {
        case .running: "running"
        case .paused: "paused"
        default: nil
        }
    }

    private func isCurrent(_ ref: ObjectIdentifier) -> Bool { session.map(ObjectIdentifier.init) == ref }

    fileprivate func changed(_ ref: ObjectIdentifier, to toState: HKWorkoutSessionState) {
        guard isCurrent(ref) else { return }
        if let word = Self.word(toState) {
            state = word
            tell()
        } else if toState == .ended {
            ending = nil
            // The Watch's own message says how it ended and normally comes first; this is for when it does not.
            let id = self.id
            Task {
                try? await Task.sleep(for: .seconds(3))
                guard self.id == id, ["starting", "running", "paused"].contains(self.state) else { return }
                self.state = "ended"
                self.tell()
            }
        }
    }

    fileprivate func received(_ messages: [LiveMessage], from ref: ObjectIdentifier) {
        guard isCurrent(ref) else { return }
        for message in messages { took(message) }
    }

    /// The Watch ended the workout, or the link dropped: after a drop the start handler brings a new session.
    fileprivate func disconnected(_ ref: ObjectIdentifier) {
        guard isCurrent(ref) else { return }
        session = nil
        tell()
    }
}

extension LiveMirror: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState, date: Date
    ) {
        let ref = ObjectIdentifier(workoutSession)
        Task { @MainActor in changed(ref, to: toState) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]
    ) {
        let ref = ObjectIdentifier(workoutSession)
        let messages = data.compactMap { LiveMessage(data: $0) }
        Task { @MainActor in received(messages, from: ref) }
    }

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?
    ) {
        let ref = ObjectIdentifier(workoutSession)
        Task { @MainActor in disconnected(ref) }
    }
}

/// Carries a mirrored session onto the main actor, where alone it is used.
private struct MirroredBox: @unchecked Sendable { let session: HKWorkoutSession }
