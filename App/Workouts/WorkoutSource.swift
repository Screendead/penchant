import Foundation
import HealthKit
import Wire

/// An `HKWorkoutSession` on this iPhone, for a session started with no Watch (iOS 26): heart rate from a strap or
/// earbuds paired to the phone, the workout saved to Health with `PenchantSession`, and HealthKit's recovery after a
/// crash. The only code on the phone that runs a workout session of its own.
final class WorkoutSource: WorkoutRunning, @unchecked Sendable {
    init() {}

    func willAsk() async -> Bool { await PhoneWorkout.shared.willAsk() }
    func connect() async -> Bool { await PhoneWorkout.shared.connect() }
    func start(id: String, kind: String, activity: String, at: Date) async -> AsyncStream<WorkoutEvent> {
        await PhoneWorkout.shared.start(id: id, kind: kind, activity: activity, at: at)
    }
    func pause() async { await PhoneWorkout.shared.session?.pause() }
    func resume() async { await PhoneWorkout.shared.session?.resume() }
    func end(save: Bool) async { await PhoneWorkout.shared.end(save: save) }
    func recovered() async -> String? { await PhoneWorkout.shared.recovered() }
}

@MainActor final class PhoneWorkout: NSObject {
    static let shared = PhoneWorkout()

    /// The running workout's session id, so a relaunch after a crash knows whose it is.
    private static let idKey = "workout.phone.session"

    private let store = HKHealthStore()
    private(set) var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var id: String?
    private var sink: AsyncStream<WorkoutEvent>.Continuation?
    private var ending = false

    private static let shares: Set<HKSampleType> = [HKObjectType.workoutType()]
    private static let reads: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]

    func willAsk() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        return (try? await store.statusForAuthorizationRequest(toShare: Self.shares, read: Self.reads)) == .shouldRequest
    }

    func connect() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            store.requestAuthorization(toShare: Self.shares, read: Self.reads) { answered, _ in c.resume(returning: answered) }
        }
    }

    func start(id: String, kind: String, activity: String, at: Date) async -> AsyncStream<WorkoutEvent> {
        // Asked first: nothing below waits, so no second start can come between the check and the workout.
        let mayRecord = await HKHealthStore.savesWorkouts(store)
        let (stream, sink) = AsyncStream.makeStream(of: WorkoutEvent.self)
        self.sink?.finish()
        self.sink = sink
        // A workout HealthKit recovered for this session carries on.
        if session != nil, self.id == id { return stream }
        guard session == nil else {
            sink.yield(.ended(reason: "Another workout is running on this iPhone."))
            sink.finish()
            return stream
        }
        guard mayRecord else {
            sink.yield(.ended(reason: "Penchant isn't allowed to save workouts to Health."))
            sink.finish()
            return stream
        }
        let configuration = HKWorkoutConfiguration(TrainActivity(kind: kind, activity: activity))
        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            hold(session, builder, id: id)
            session.prepare()
            session.startActivity(with: at)
            let began = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                builder.beginCollection(withStart: at) { ok, _ in c.resume(returning: ok) }
            }
            guard began else { throw StartFailed() }
        } catch {
            session?.end()
            release()
            sink.yield(.ended(reason: "The workout couldn't start."))
            sink.finish()
        }
        return stream
    }

    private struct StartFailed: Error {}

    func recovered() async -> String? {
        guard HKHealthStore.isHealthDataAvailable(), session == nil else { return id }
        let box = await withCheckedContinuation { (c: CheckedContinuation<SessionBox, Never>) in
            store.recoverActiveWorkoutSession { session, _ in c.resume(returning: SessionBox(session: session)) }
        }
        guard let session = box.session, let id = UserDefaults.standard.string(forKey: Self.idKey) else {
            UserDefaults.standard.removeObject(forKey: Self.idKey)
            return nil
        }
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: session.workoutConfiguration)
        session.delegate = self
        builder.delegate = self
        hold(session, builder, id: id)
        return id
    }

    /// Apple's order: stop the activity, end the collection once stopped, save or discard, then end the session.
    func end(save: Bool) async {
        guard let session, let builder, !ending else { return }
        ending = true
        let now = Date()
        if session.state == .running || session.state == .paused {
            session.stopActivity(with: now)
            for _ in 0..<30 where session.state != .stopped { try? await Task.sleep(for: .milliseconds(100)) }
        }
        if save {
            var metadata: [String: Any] = [HKMetadataKeyWorkoutBrandName: "Penchant"]
            if let id { metadata[WorkoutMark.sessionKey] = id }
            let box = MetadataBox(metadata: metadata)
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                builder.addMetadata(box.metadata) { _, _ in c.resume() }
            }
        }
        let ended = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            builder.endCollection(withEnd: now) { ok, _ in c.resume(returning: ok) }
        }
        if save, ended {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                builder.finishWorkout { _, _ in c.resume() }
            }
        } else {
            builder.discardWorkout()
        }
        session.end()
        sink?.yield(.ended(reason: nil))
        release()
    }

    private func hold(_ session: HKWorkoutSession, _ builder: HKLiveWorkoutBuilder, id: String) {
        self.session = session
        self.builder = builder
        self.id = id
        ending = false
        UserDefaults.standard.set(id, forKey: Self.idKey)
    }

    private func release() {
        sink?.finish()
        sink = nil
        session = nil
        builder = nil
        id = nil
        ending = false
        UserDefaults.standard.removeObject(forKey: Self.idKey)
    }

    private func isCurrent(_ ref: ObjectIdentifier) -> Bool { session.map(ObjectIdentifier.init) == ref }

    fileprivate func changed(_ ref: ObjectIdentifier, to state: HKWorkoutSessionState, from old: HKWorkoutSessionState) {
        guard isCurrent(ref), !ending else { return }
        switch state {
        case .paused: sink?.yield(.paused)
        case .running where old == .paused: sink?.yield(.resumed)
        case .ended, .stopped:
            sink?.yield(.ended(reason: "Another workout took over."))
            session?.end()
            release()
        default: break
        }
    }

    fileprivate func failed(_ ref: ObjectIdentifier) {
        guard isCurrent(ref), !ending else { return }
        sink?.yield(.ended(reason: "The workout stopped."))
        session?.end()
        release()
    }

    fileprivate func heart(_ bpm: Int, from ref: ObjectIdentifier) {
        guard isCurrent(ref), !ending else { return }
        sink?.yield(.heart(bpm: bpm))
    }
}

extension PhoneWorkout: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState, date: Date
    ) {
        let ref = ObjectIdentifier(workoutSession)
        Task { @MainActor in changed(ref, to: toState, from: fromState) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let ref = ObjectIdentifier(workoutSession)
        Task { @MainActor in failed(ref) }
    }
}

extension PhoneWorkout: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(
        _ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>
    ) {
        let heartType = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartType),
            let bpm = workoutBuilder.statistics(for: heartType)?.mostRecentQuantity()?
                .doubleValue(for: HKUnit.count().unitDivided(by: .minute())), bpm > 0
        else { return }
        guard let owner = workoutBuilder.workoutSession else { return }
        let ref = ObjectIdentifier(owner)
        let whole = Int(bpm.rounded())
        Task { @MainActor in heart(whole, from: ref) }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

/// Carry HealthKit objects onto the main actor, where alone they are used.
private struct SessionBox: @unchecked Sendable { let session: HKWorkoutSession? }
private struct MetadataBox: @unchecked Sendable { let metadata: [String: Any] }

extension HKHealthStore {
    /// Whether Penchant may save workouts. HealthKit answers in its own time and holds the caller until it does, so never on
    /// the main thread.
    @concurrent nonisolated static func savesWorkouts(_ store: HKHealthStore) async -> Bool {
        isHealthDataAvailable() && store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }
}
