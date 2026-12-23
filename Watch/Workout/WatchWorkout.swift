import Foundation
import HealthKit
import UserNotifications
import WatchConnectivity
import WatchKit
import Wire

/// A session as a workout on the Watch: the `HKWorkoutSession` and its live builder, mirrored to the iPhone so its
/// player follows. The Watch owns the workout: it records and saves it to Health, checks the stop ceiling itself and
/// sends the heart rate every few seconds; the iPhone sends the step to show and may pause, resume or end it. Every
/// message is a `LiveMessage`, handed to `sendToRemoteWorkoutSession` without waiting: the link drops and comes back
/// and the workout never depends on it. How a workout ended is kept here until the iPhone says it is logged.
@MainActor final class WatchWorkout: NSObject, WatchWorkoutDriving {
    static let shared = WatchWorkout()

    /// Readings go to the iPhone no more often than this.
    private static let sendEvery: TimeInterval = 3
    /// A workout ended on the wrist sooner than this was a mis-tap: not saved.
    private static let worthSaving: TimeInterval = 60
    private static let mirrorTries = 6

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var active: TrainActive?
    private var judge = HeartJudge(bounds: HeartBounds())
    private var lastSent = Date.distantPast
    private var tries = 0
    private var finishing = false
    /// A workout is being started: until it runs it cannot be ended, so an end asked for meanwhile waits in `endAsked`.
    private var beginning = false
    private var endAsked: EndAsked?
    private struct EndAsked { let save: Bool? }
    /// The iPhone asked for another workout while the last one was being saved.
    private var queued: HKWorkoutConfiguration?
    /// The step the wrist last felt begin, and the one it was last warned of.
    private var felt: String?
    private var warned: String?
    private var beat: Task<Void, Never>?
    private weak var model: WatchTrainModel?

    func attach(_ model: WatchTrainModel) {
        self.model = model
        model.driver = self
        model.take(TrainFiles.today)
    }

    /// Today's list from the phone's application context; no key means no sessions.
    func take(_ today: TrainToday?) {
        TrainFiles.today = today
        model?.take(today)
    }

    private var face: TrainFace? {
        get { model?.face }
        set { model?.face = newValue }
    }

    // MARK: Starting

    func start(_ planned: TrainToday.Session) {
        guard face == nil else { return }
        let activity = TrainActivity(kind: planned.kind, activity: planned.activity)
        let meta = TrainActive(
            id: planned.id, title: planned.title, kind: planned.kind, ceiling: planned.stop, max: model?.today?.max,
            by: "watch", run: UUID().uuidString, uid: WatchFiles.load().context?.uid)
        Task { await begin(HKWorkoutConfiguration(activity), meta) }
    }

    /// The iPhone's player asked for it (`startWatchApp`). Which session it is follows in the iPhone's first
    /// message; until then it is the one of today's that runs as this activity, when there is exactly one.
    func start(_ configuration: HKWorkoutConfiguration) {
        guard face == nil else {
            finishing ? queued = configuration : sendState()
            return
        }
        let today = TrainFiles.today
        let matches = (today?.current(Date(), .current) ?? []).filter {
            HKWorkoutConfiguration(TrainActivity(kind: $0.kind, activity: $0.activity)).activityType
                == configuration.activityType
        }
        let guess = matches.count == 1 ? matches[0] : nil
        let strength = configuration.activityType == .traditionalStrengthTraining
        let meta = TrainActive(
            id: guess?.id, title: guess?.title ?? (strength ? "Strength" : "Workout"),
            kind: guess?.kind ?? (strength ? "strength" : "easy"), ceiling: guess?.stop, max: today?.max, by: "phone",
            run: UUID().uuidString, uid: WatchFiles.load().context?.uid)
        Task { await begin(configuration, meta) }
    }

    /// The app was relaunched with a workout still running.
    func recover() {
        store.recoverActiveWorkoutSession { session, _ in
            let box = SessionBox(session: session)
            Task { @MainActor in
                guard let session = box.session else {
                    TrainFiles.active = nil
                    return
                }
                self.adopt(session)
            }
        }
    }

    /// The sheet shows only while a type of this set was never put to the wearer; after that the share answer is
    /// read. The iPhone asks for the same set.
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

    private func begin(_ configuration: HKWorkoutConfiguration, _ meta: TrainActive) async {
        model?.summary = nil
        model?.problem = nil
        face = TrainFace(phase: .starting, title: meta.title, kind: meta.kind, max: meta.max, ceiling: meta.ceiling)
        beginning = true
        endAsked = nil
        defer { beginning = false }
        let allowed = await authorised()
        guard endAsked == nil else {
            face = nil
            return
        }
        guard allowed else {
            face = nil
            model?.problem = .health
            failed("health", meta)
            return
        }
        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            hold(session, builder, meta)
            session.prepare()
            // Mirroring asked for before the session is prepared fails on watchOS 26 (Apple's forum thread 804276).
            await reached(.prepared, within: 3)
            mirror()
            let start = Date()
            session.startActivity(with: start)
            let began = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                builder.beginCollection(withStart: start) { ok, _ in c.resume(returning: ok) }
            }
            guard began else { throw StartFailed() }
            face?.started = start
            if face?.phase == .starting { face?.phase = .running }
            WKInterfaceDevice.current().play(.start)
            beginning = false
            if let endAsked { return await finish(save: endAsked.save) }
            sendState()
        } catch {
            session?.end()
            drop()
            model?.problem = .failed
            failed("failed", meta)
        }
    }

    private struct StartFailed: Error {}

    /// Tells the iPhone a start it asked for did not begin, so its player says why instead of waiting out its
    /// deadline. No session exists to mirror, so WatchConnectivity carries it: a message while the iPhone is
    /// reachable, else a user info, which the iPhone ignores once stale.
    private func failed(_ why: String, _ meta: TrainActive) {
        guard meta.by == "phone", WCSession.isSupported() else { return }
        var message = LiveMessage(.failed)
        message.id = meta.id
        message.by = meta.by
        message.why = why
        message.at = Date().timeIntervalSince1970
        let payload = message.data
        Task { @MainActor in
            let link = WCSession.default
            // Opened by the iPhone, the app may still be activating its session.
            for _ in 0..<30 where link.activationState != .activated {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard link.activationState == .activated else { return }
            guard link.isReachable else {
                link.transferUserInfo([LiveMessage.failedKey: payload])
                return
            }
            link.sendMessage([LiveMessage.failedKey: payload], replyHandler: nil) { _ in
                Task { @MainActor in _ = WCSession.default.transferUserInfo([LiveMessage.failedKey: payload]) }
            }
        }
    }

    private func adopt(_ session: HKWorkoutSession) {
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        session.delegate = self
        builder.delegate = self
        let strength = session.workoutConfiguration.activityType == .traditionalStrengthTraining
        let meta =
            TrainFiles.active
            ?? TrainActive(
                id: nil, title: strength ? "Strength" : "Workout", kind: strength ? "strength" : "easy", ceiling: nil,
                max: TrainFiles.today?.max, by: "watch", run: UUID().uuidString, uid: WatchFiles.load().context?.uid)
        hold(session, builder, meta)
        var face = TrainFace(phase: .running, title: meta.title, kind: meta.kind, max: meta.max, ceiling: meta.ceiling)
        if session.state == .paused {
            face.phase = .paused
            face.held = builder.elapsedTime
        } else {
            face.started = Date().addingTimeInterval(-builder.elapsedTime)
        }
        self.face = face
        mirror()
    }

    private func hold(_ session: HKWorkoutSession, _ builder: HKLiveWorkoutBuilder, _ meta: TrainActive) {
        self.session = session
        self.builder = builder
        active = meta
        TrainFiles.active = meta
        judge = HeartJudge(bounds: HeartBounds(ceiling: meta.ceiling))
        tries = 0
        finishing = false
        lastSent = .distantPast
        felt = nil
        warned = nil
        beat?.cancel()
        beat = Task { [weak self] in
            while !Task.isCancelled {
                self?.feel(Date())
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func drop() {
        beat?.cancel()
        beat = nil
        session = nil
        builder = nil
        active = nil
        face = nil
        TrainFiles.active = nil
    }

    private func reached(_ state: HKWorkoutSessionState, within seconds: Double) async {
        for _ in 0..<Int(seconds * 10) {
            if session?.state == state { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func isCurrent(_ id: ObjectIdentifier) -> Bool { session.map(ObjectIdentifier.init) == id }

    // MARK: The link to the iPhone

    private func mirror() {
        guard let session, [.prepared, .running, .paused].contains(session.state) else { return }
        tries += 1
        let id = ObjectIdentifier(session)
        session.startMirroringToCompanionDevice { started, _ in
            Task { @MainActor in
                guard self.isCurrent(id), !self.finishing else { return }
                if started {
                    self.face?.linked = true
                    self.sendState()
                } else if self.tries < Self.mirrorTries {
                    try? await Task.sleep(for: .seconds(5))
                    if self.isCurrent(id), self.face?.linked == false { self.mirror() }
                }
            }
        }
    }

    private func send(_ message: LiveMessage) {
        guard let session, session.state != .notStarted, tries > 0 else { return }
        var message = message
        name(&message)
        session.sendToRemoteWorkoutSession(data: message.data) { _, _ in }
    }

    /// Whose workout every word is about.
    private func name(_ message: inout LiveMessage) {
        message.id = active?.id
        message.run = active?.run
        message.uid = active?.uid
    }

    private func stateWord() -> String {
        switch face?.phase {
        case .running: "running"
        case .paused: "paused"
        case .saving: "ended"
        default: "starting"
        }
    }

    private func stamp(_ message: inout LiveMessage) {
        message.st = stateWord()
        message.t0 = builder?.startDate?.timeIntervalSince1970
        message.by = active?.by
    }

    private func sendState() {
        var message = LiveMessage(.state)
        stamp(&message)
        message.at = Date().timeIntervalSince1970
        message.ceiling = judge.bounds.ceiling
        send(message)
        if face?.linked != true { relay(message, LiveMessage.stateKey) }
    }

    /// By WatchConnectivity, which wakes the iPhone app in the background, mirror or no mirror.
    private func relay(_ message: LiveMessage, _ key: String) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable
        else { return }
        var message = message
        name(&message)
        WCSession.default.sendMessage([key: message.data], replyHandler: nil, errorHandler: nil)
    }

    /// A tap: by both roads, since a mirror that has just dropped takes it without a word. The iPhone acts on it once.
    private func say(_ command: LiveMessage.Command) {
        let now = Date()
        var message = LiveMessage(.command)
        stamp(&message)
        message.c = command.rawValue
        message.at = now.timeIntervalSince1970
        message.s = face?.shown(now)?.s
        send(message)
        relay(message, LiveMessage.commandKey)
    }

    private func took(_ message: LiveMessage) {
        switch message.kindRead {
        case .hello:
            sendState()
        case .begin:
            guard var meta = active else { return }
            meta.id = message.id ?? meta.id
            if let run = message.run, run != meta.run {
                // The iPhone's session has this workout now, whoever began it, and its log is the iPhone's to write.
                meta.run = run
                meta.by = "phone"
            }
            meta.title = message.title ?? meta.title
            meta.kind = message.kind ?? meta.kind
            meta.ceiling = message.ceiling
            meta.max = message.max ?? meta.max
            active = meta
            TrainFiles.active = meta
            judge.bounds.ceiling = meta.ceiling
            face?.title = meta.title
            face?.kind = meta.kind
            face?.ceiling = meta.ceiling
            face?.max = meta.max
            sendState()
        case .cue:
            take(cue: message.cue)
        case .end:
            Task { await finish(save: message.save) }
        case .clear:
            face?.stopped = nil
        case .command:
            message.command == .pause ? session?.pause() : session?.resume()
        case .logged:
            TrainFiles.ends.removeAll { $0.run == message.run }
        default:
            break
        }
    }

    /// A cue by the mirror or by WatchConnectivity, the second road for when the mirror is down. The newer stands.
    private func take(cue: TrainCue?) {
        guard let cue, face != nil, cue.n >= face?.cue?.n ?? .min else { return }
        face?.cue = cue
        judge.bounds.low = cue.lo
        judge.bounds.high = cue.hi
        feel(Date())
    }

    /// A word by WatchConnectivity. One queued there may come long after its workout.
    func took(linked message: LiveMessage) {
        switch message.kindRead {
        case .cue, .begin, .logged: took(message)
        case .end, .clear, .command: if message.run != nil, message.run == active?.run { took(message) }
        default: break
        }
    }

    /// Says again how each workout ended that the iPhone has not said is logged, for the account it now has open.
    func sayEnds(to uid: String?) {
        guard let uid, WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let going = WCSession.default.outstandingUserInfoTransfers.compactMap { $0.userInfo[LiveMessage.endedKey] as? Data }
            .compactMap { LiveMessage(data: $0)?.run }
        for end in TrainFiles.ends where (end.uid ?? uid) == uid && !going.contains(end.run ?? "") {
            WCSession.default.transferUserInfo([LiveMessage.endedKey: end.data])
        }
    }

    /// Twice a second and at each cue: the wrist feels each step begin and, a few seconds before a timed one ends, a
    /// lighter warning; the iPhone is told of both (marks) so it can sound them.
    private func feel(_ now: Date) {
        guard let face, face.phase == .running, face.stopped == nil, !finishing, let shown = face.shown(now) else {
            return
        }
        let step = shown.s ?? "\(shown.title)|\(shown.label ?? "")|\(shown.set ?? 0)"
        let taps = shown.taps != false
        guard let felt else {
            // The first step: the start's own tap has just played.
            self.felt = step
            return
        }
        if step != felt {
            self.felt = step
            warned = nil
            // The session's end has its own tap as the workout saves.
            if taps, step != "end" { TrainTaps.step() }
            mark(step, "now")
        } else if warned != step, let end = shown.endDate, let total = shown.total, total >= TrainTaps.warnMinimum {
            let left = end.timeIntervalSince(now)
            guard left > 0, left <= TrainTaps.warnBefore else { return }
            warned = step
            if taps { TrainTaps.soon() }
            mark(step, "soon")
        }
    }

    private func mark(_ step: String, _ word: String) {
        var message = LiveMessage(.mark)
        message.s = step
        message.w = word
        message.at = Date().timeIntervalSince1970
        send(message)
        // The iPhone sounds each mark once, whichever road brings it first.
        relay(message, LiveMessage.markKey)
    }

    /// The clock stops: the step shown is held with its seconds left, so the Watch does not move through steps not
    /// reached while the iPhone sleeps. A newer cue replaces it.
    private func freeze(_ now: Date) {
        guard var cue = face?.cue?.shown(at: now), cue.paused != true else { return }
        if let end = cue.endDate {
            cue.left = Int32(max(0, end.timeIntervalSince(now).rounded(.up)))
            cue.ends = nil
        }
        cue.paused = true
        face?.cue = cue
    }

    private func thaw(_ now: Date) {
        guard var cue = face?.cue, cue.paused == true else { return }
        if let left = cue.left {
            cue.ends = now.addingTimeInterval(TimeInterval(left)).timeIntervalSince1970
            cue.left = nil
        }
        cue.paused = nil
        face?.cue = cue
    }

    // MARK: The wrist

    func pause() {
        session?.pause()
        say(.pause)
        WKInterfaceDevice.current().play(.click)
    }

    func resume() {
        session?.resume()
        say(.resume)
        WKInterfaceDevice.current().play(.click)
    }

    func done() {
        say(.done)
        WKInterfaceDevice.current().play(.click)
    }

    func next() {
        say(.next)
        WKInterfaceDevice.current().play(.click)
    }

    func end() {
        say(.end)
        Task { await finish(save: nil) }
    }

    func carryOn() {
        face?.stopped = nil
        say(.resume)
    }

    /// A workout is running with the steps from the iPhone and the taps on.
    var cueing: Bool { face?.cue != nil && face?.cue?.taps != false }

    // MARK: Readings

    fileprivate func collected(bpm: Double?, at: Date?, kcal: Double?, heartIsNew: Bool) {
        guard face != nil, !finishing else { return }
        face?.kcal = kcal
        guard let bpm, let at, bpm > 0 else { return }
        let whole = Int32(bpm.rounded())
        face?.bpm = whole
        guard heartIsNew else { return }
        let atMs = Int64((at.timeIntervalSince1970 * 1000).rounded())
        let verdict = judge.judge(bpm: whole, atMs: atMs, paused: face?.phase != .running)
        if verdict == .stop, face?.stopped == nil { breached(whole, at: at) }
        let now = Date()
        guard now.timeIntervalSince(lastSent) >= Self.sendEvery else { return }
        lastSent = now
        var message = LiveMessage(.vitals)
        message.at = at.timeIntervalSince1970
        message.bpm = whole
        message.kcal = kcal.map { ($0 * 10).rounded() / 10 }
        stamp(&message)
        send(message)
    }

    private func breached(_ bpm: Int32, at: Date) {
        face?.stopped = bpm
        var message = LiveMessage(.stop)
        message.bpm = bpm
        message.at = at.timeIntervalSince1970
        message.ceiling = judge.bounds.ceiling
        stamp(&message)
        send(message)
        relay(message, LiveMessage.commandKey)
        Task {
            // Three strong taps, then one every 10 s while the rate stays over the ceiling and the screen is unanswered.
            for _ in 0..<3 {
                WKInterfaceDevice.current().play(.failure)
                try? await Task.sleep(for: .milliseconds(900))
            }
            while face?.stopped != nil {
                try? await Task.sleep(for: .seconds(10))
                guard face?.stopped != nil, let limit = judge.bounds.ceiling, (face?.bpm ?? 0) >= limit else { continue }
                WKInterfaceDevice.current().play(.notification)
            }
        }
    }

    // MARK: Ending

    /// Apple's order: stop the activity, end the collection once the session has stopped, save, then end the session.
    private func finish(save wanted: Bool?) async {
        if beginning {
            endAsked = EndAsked(save: wanted)
            return
        }
        guard let session, let builder, !finishing else { return }
        finishing = true
        face?.held = builder.elapsedTime
        face?.phase = .saving
        face?.stopped = nil
        let now = Date()
        if session.state == .running || session.state == .paused {
            session.stopActivity(with: now)
            await reached(.stopped, within: 3)
        }
        let seconds = builder.elapsedTime
        let save = wanted ?? (seconds >= Self.worthSaving)
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let heart = builder.statistics(for: HKQuantityType(.heartRate))
        let avg = heart?.averageQuantity()?.doubleValue(for: perMinute).rounded()
        let peak = heart?.maximumQuantity()?.doubleValue(for: perMinute).rounded()
        let kcal = builder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?
            .doubleValue(for: .kilocalorie())
        var outcome: TrainSummary.Outcome = wanted == false ? .discarded : .short
        if save {
            // How the iPhone tells this workout from one the Workout app saved.
            var metadata: [String: Any] = [HKMetadataKeyWorkoutBrandName: "Penchant"]
            if let id = active?.id { metadata[WorkoutMark.sessionKey] = id }
            let box = MetadataBox(metadata: metadata)
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                builder.addMetadata(box.metadata) { _, _ in c.resume() }
            }
        }
        let ended = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            builder.endCollection(withEnd: now) { ok, _ in c.resume(returning: ok) }
        }
        if save {
            var finished = false
            if ended {
                finished = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                    // No workout and no error is a save made while the Watch is locked.
                    builder.finishWorkout { workout, error in c.resume(returning: workout != nil || error == nil) }
                }
            }
            outcome = finished ? .saved : .failed
        } else {
            builder.discardWorkout()
        }
        let saved = outcome == .saved
        var message = LiveMessage(.ended)
        stamp(&message)
        message.at = now.timeIntervalSince1970
        message.save = saved
        message.secs = seconds.rounded()
        message.avg = avg.map { Int32($0) }
        message.peak = peak.map { Int32($0) }
        message.kcal = kcal.map { ($0 * 10).rounded() / 10 }
        message.st = "ended"
        if wanted == false { message.why = LiveMessage.discarded }
        // For a session the plan no longer has when the iPhone hears.
        message.title = active?.title
        message.kind = active?.kind
        name(&message)
        TrainFiles.ends.append(message)
        send(message)
        // And by the slower road that always arrives: the mirror may be down.
        if WCSession.isSupported(), WCSession.default.activationState == .activated {
            WCSession.default.transferUserInfo([LiveMessage.endedKey: message.data])
        }
        session.end()
        session.stopMirroringToCompanionDevice { _, _ in }
        let title = active?.title ?? face?.title ?? ""
        drop()
        model?.summary = TrainSummary(
            title: title, outcome: outcome, seconds: seconds, avg: message.avg, peak: message.peak, kcal: kcal)
        WKInterfaceDevice.current().play(saved ? .success : .stop)
        if let queued {
            self.queued = nil
            start(queued)
        }
    }

    fileprivate func changed(_ id: ObjectIdentifier, to state: HKWorkoutSessionState) {
        guard isCurrent(id), !finishing else { return }
        switch state {
        case .running:
            face?.started = Date().addingTimeInterval(-(builder?.elapsedTime ?? 0))
            if face?.phase == .paused { thaw(Date()) }
            face?.phase = .running
            // The start did not see the session prepared in time.
            if tries == 0 { mirror() }
        case .paused:
            face?.held = builder?.elapsedTime ?? 0
            freeze(Date())
            face?.phase = .paused
        case .stopped:
            // The iPhone stopped it. Its word on whether to save travels beside the stop and may land after it.
            Task {
                try? await Task.sleep(for: .milliseconds(1500))
                await finish(save: nil)
            }
            return
        case .ended:
            // Another app's workout took the Watch.
            Task { await finish(save: nil) }
            return
        default:
            return
        }
        sendState()
    }

    fileprivate func failed(_ id: ObjectIdentifier) {
        guard isCurrent(id) else { return }
        Task { await finish(save: nil) }
    }

    fileprivate func received(_ messages: [LiveMessage], from id: ObjectIdentifier) {
        guard isCurrent(id) else { return }
        face?.linked = true
        for message in messages { took(message) }
    }

    fileprivate func disconnected(_ id: ObjectIdentifier) async {
        guard isCurrent(id), !finishing else { return }
        face?.linked = false
        // The system reconnects by itself; on 26 it sometimes does not, so ask again if nothing has been heard.
        try? await Task.sleep(for: .seconds(5))
        if isCurrent(id), face?.linked == false, tries < Self.mirrorTries { mirror() }
    }
}

extension WatchWorkout: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState, date: Date
    ) {
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in changed(id, to: toState) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in failed(id) }
    }

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]
    ) {
        let id = ObjectIdentifier(workoutSession)
        let messages = data.compactMap { LiveMessage(data: $0) }
        Task { @MainActor in received(messages, from: id) }
    }

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?
    ) {
        let id = ObjectIdentifier(workoutSession)
        Task { @MainActor in await disconnected(id) }
    }
}

extension WatchWorkout: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(
        _ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>
    ) {
        let heartType = HKQuantityType(.heartRate)
        let heart = workoutBuilder.statistics(for: heartType)
        let bpm = heart?.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        let at = heart?.mostRecentQuantityDateInterval()?.end
        let kcal = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?
            .doubleValue(for: .kilocalorie())
        let heartIsNew = collectedTypes.contains(heartType)
        Task { @MainActor in collected(bpm: bpm, at: at, kcal: kcal, heartIsNew: heartIsNew) }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

/// Carry HealthKit objects onto the main actor, where alone they are used.
private struct SessionBox: @unchecked Sendable { let session: HKWorkoutSession? }
private struct MetadataBox: @unchecked Sendable { let metadata: [String: Any] }

/// The wrist's own language for a session's steps, apart from every system alert: three rising taps as a step
/// begins, two light clicks a few seconds before a timed one ends. Each is under a second, since a haptic pauses the
/// heart-rate sensor while it plays.
enum TrainTaps {
    static let warnBefore: TimeInterval = 5
    /// Apart enough that the three taps stay three on the wrist.
    static let stepGap: TimeInterval = 0.35
    /// Steps shorter than this get no warning: it would land on their start.
    static let warnMinimum: Int32 = 15

    @MainActor static func step() { play([.directionUp, .directionUp, .directionUp], every: stepGap) }
    @MainActor static func soon() { play([.click, .click], every: 0.2) }

    @MainActor private static func play(_ taps: [WKHapticType], every gap: TimeInterval) {
        for (i, tap) in taps.enumerated() {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(gap * Double(i)))
                WKInterfaceDevice.current().play(tap)
            }
        }
    }
}

/// The Watch's own store for Train, under the frozen Watch's keys: the last list and the workout under way.
enum TrainFiles {
    private static let todayKey = "watch.train"
    private static let activeKey = "watch.train.active"
    private static let endsKey = "watch.train.ends"
    private static var defaults: UserDefaults { .standard }

    static var today: TrainToday? {
        get { defaults.data(forKey: todayKey).flatMap(TrainToday.init(data:)) }
        set { defaults.set(newValue?.data, forKey: todayKey) }
    }

    /// How workouts ended, until the iPhone says each is logged or a week has passed.
    static var ends: [LiveMessage] {
        get {
            let week = Date().timeIntervalSince1970 - 7 * 86_400
            return (defaults.array(forKey: endsKey) as? [Data] ?? []).compactMap(LiveMessage.init(data:)).filter { ($0.at ?? 0) > week }
        }
        set { defaults.set(newValue.suffix(12).map(\.data), forKey: endsKey) }
    }

    static var active: TrainActive? {
        get { defaults.data(forKey: activeKey).flatMap { try? JSONDecoder().decode(TrainActive.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: activeKey) }
    }
}

/// HealthKit hands a workout to the app through its delegate: the iPhone's start (`startWatchApp`) and a relaunch
/// with a workout still running. It is also the notification centre's delegate: the iPhone's step alerts reach the
/// Watch while the iPhone is locked, and during a workout the Watch taps each step itself, so those stay quiet here.
final class WatchAppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let step = notification.request.content.threadIdentifier == "train-player"
        let reply = PresentBox(call: completionHandler)
        Task { @MainActor in
            reply.call(step && WatchWorkout.shared.cueing ? [] : [.banner, .sound, .list])
        }
    }

    private struct PresentBox: @unchecked Sendable { let call: (UNNotificationPresentationOptions) -> Void }

    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        let box = ConfigurationBox(configuration: workoutConfiguration)
        Task { @MainActor in WatchWorkout.shared.start(box.configuration) }
    }

    func handleActiveWorkoutRecovery() {
        Task { @MainActor in WatchWorkout.shared.recover() }
    }

    private struct ConfigurationBox: @unchecked Sendable { let configuration: HKWorkoutConfiguration }
}
