import Engine
import Foundation
@preconcurrency import HealthKit
import Store
import UIKit

/// Apple Health on the phone: the only file that imports HealthKit. Readings go to the sealed `health-daily`
/// device file and never leave the device, but for `workouts`. Nothing is written to Health here.
final class HealthSource: HealthReading, @unchecked Sendable {
    private let store = HKHealthStore()
    private let refreshing = NSLock()
    private var busy = false
    /// Files a refresh asked for while another ran; the running one reads again for them before it stops.
    private var queued: HealthFiles?
    private var unlockWait: NSObjectProtocol?

    private let observing = NSLock()
    private var observers: [HKObserverQuery] = []
    private var observedUid: String?

    /// A first sync reads this far back, and a deletion re-reads its metric this far back: HealthKit gives only a
    /// deleted sample's id, never its day.
    static let lookbackDays = 730

    // MARK: The read set (watch-and-system.md section 7), per topic

    static func types(_ topic: HealthTopic) -> Set<HKObjectType> {
        switch topic {
        case .sleep:
            [
                HKCategoryType(.sleepAnalysis), HKQuantityType(.appleSleepingWristTemperature),
                HKQuantityType(.respiratoryRate),
            ]
        case .heart:
            [
                HKQuantityType(.heartRate), HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.restingHeartRate),
                HKQuantityType(.oxygenSaturation), HKQuantityType(.vo2Max),
            ]
        case .activity: [HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned)]
        case .workouts:
            [HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)]
        case .body: [HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage), HKQuantityType(.height)]
        case .mindful: [HKCategoryType(.mindfulSession)]
        case .stateOfMind: [HKObjectType.stateOfMindType()]
        case .cycle: [HKCategoryType(.menstrualFlow)]
        }
    }

    // MARK: Asking

    func access(_ topic: HealthTopic, in files: HealthFiles) async -> HealthAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        guard Self.asked(files).contains(topic) else { return .notAsked }
        // A type added to the topic since it was asked makes the system's sheet due again.
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: Self.types(topic))
        return status == .shouldRequest ? .notAsked : .connected
    }

    func connect(_ topic: HealthTopic, in files: HealthFiles) async -> Bool { await connect([topic], in: files) }

    func connect(_ topics: [HealthTopic], in files: HealthFiles) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        do {
            // A session's heart rate is asked for with its workouts, but not counted in `types`: that would ask again
            // everyone who has connected workouts already.
            let also: Set<HKObjectType> = topics.contains(.workouts) ? [HKQuantityType(.heartRate)] : []
            try await store.requestAuthorization(toShare: [], read: topics.reduce(into: also) { $0.formUnion(Self.types($1)) })
        } catch {
            return false
        }
        if let file = files.asked {
            file.write(Self.asked(files).union(topics).map(\.rawValue).sorted())
        }
        if observing.withLock({ observedUid == files.uid }) { await observe(files) }
        return true
    }

    private static func asked(_ files: HealthFiles) -> Set<HealthTopic> {
        Set((files.asked?.read([String].self) ?? []).compactMap(HealthTopic.init(rawValue:)))
    }

    // MARK: Body mass for the Weight page

    func latestBodyMass(in files: HealthFiles) async -> BodyMassReading? {
        guard await access(.body, in: files) == .connected else { return nil }
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        guard let sample = try? await query.result(for: store).first else { return nil }
        return BodyMassReading(kg: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)), at: sample.endDate)
    }

    func bodyDays(since: Date, in files: HealthFiles) async -> [BodyDay] {
        guard await access(.body, in: files) == .connected else { return [] }
        var rows: [String: [String: Double]] = [:]
        for metric in metrics(.body) where metric.id != "height" {
            for (day, values) in (try? await metric.read(since, Date())) ?? [:] { rows[day, default: [:]].merge(values) { a, _ in a } }
        }
        return rows.compactMap { key, row in
            DayKey(parsing: key).map { BodyDay(day: $0, kg: row["bodyMass"], fat: row["bodyFatPercentage"].flatMap { (0.02...0.6).contains($0) ? $0 : nil }) }
        }
        .sorted { $0.day < $1.day }
    }

    // MARK: Workouts, for the record of training outside the plan

    /// The key the Watch app marks a session's workout with (`WorkoutMark`), as the older apps did.
    private static let sessionKey = "PenchantSession"

    func workouts(since: Date, in files: HealthFiles) async -> [HealthWorkout] {
        guard await access(.workouts, in: files) == .connected else { return [] }
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictStartDate))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        return ((try? await query.result(for: store)) ?? []).map { w in
            let metres = [HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)]
                .compactMap { w.statistics(for: $0)?.sumQuantity()?.doubleValue(for: .meter()) }.reduce(0, +)
            return HealthWorkout(
                start: w.startDate, end: w.endDate, activity: Self.word(w.workoutActivityType), km: metres > 0 ? metres / 1000 : nil,
                own: w.metadata?[Self.sessionKey] != nil, session: w.metadata?[Self.sessionKey] as? String)
        }
    }

    func heart(from: Date, to: Date, every seconds: Int, in files: HealthFiles) async -> [HeartPoint] {
        guard to > from, HKHealthStore.isHealthDataAvailable(), !Self.asked(files).isDisjoint(with: [.heart, .workouts]) else { return [] }
        let beats = HKUnit.count().unitDivided(by: .minute())
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: HKQuery.predicateForSamples(withStart: from, end: to)),
            options: .discreteAverage, anchorDate: from, intervalComponents: DateComponents(second: seconds))
        guard let found = try? await query.result(for: store) else { return [] }
        var out: [HeartPoint] = []
        found.enumerateStatistics(from: from, to: to) { bucket, _ in
            guard let bpm = bucket.averageQuantity()?.doubleValue(for: beats) else { return }
            out.append(HeartPoint(sec: Int(bucket.startDate.timeIntervalSince(from)) + seconds / 2, bpm: Int(bpm.rounded())))
        }
        return out
    }

    private static func word(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: "running"
        case .walking: "walking"
        case .hiking: "hiking"
        case .cycling: "cycling"
        case .swimming: "swimming"
        case .rowing: "rowing"
        case .elliptical: "elliptical"
        case .stairClimbing, .stairs: "stairs"
        case .traditionalStrengthTraining: "strength training"
        case .functionalStrengthTraining: "functional strength"
        case .highIntensityIntervalTraining: "HIIT"
        case .crossTraining: "cross training"
        case .coreTraining: "core training"
        case .yoga: "yoga"
        case .pilates: "pilates"
        case .socialDance, .cardioDance: "dance"
        case .boxing, .kickboxing: "boxing"
        case .martialArts: "martial arts"
        case .climbing: "climbing"
        case .soccer: "football"
        case .basketball: "basketball"
        case .tennis: "tennis"
        case .badminton: "badminton"
        case .squash: "squash"
        case .golf: "golf"
        case .mixedCardio: "mixed cardio"
        case .flexibility: "flexibility"
        case .cooldown: "cooldown"
        default: "workout"
        }
    }

    // MARK: The daily file

    func refresh(_ files: HealthFiles) async {
        guard HKHealthStore.isHealthDataAvailable(), files.daily != nil else { return }
        let claimed = refreshing.withLock { () -> Bool in
            if busy {
                queued = files
                return false
            }
            busy = true
            return true
        }
        guard claimed else { return }
        var next: HealthFiles? = files
        while let current = next {
            await read(current)
            next = refreshing.withLock {
                let again = queued
                queued = nil
                if again == nil { busy = false }
                return again
            }
        }
    }

    private func read(_ files: HealthFiles) async {
        guard let file = files.daily else { return }
        // Behind the lock the topics read as never asked and the days as none, which would drop every anchor.
        if file.heldByLock || files.asked?.heldByLock == true { return refreshOnUnlock(files) }
        let anchors = AnchorStore(uid: files.uid)
        var daily: HealthDaily
        if let held = file.read(HealthDaily.self) {
            daily = held
        } else {
            // Anchors without their file would skip everything already read.
            anchors.dropAll()
            daily = HealthDaily()
        }
        let today = HealthDay.start(Date())
        let since = HealthDay.add(-Self.lookbackDays, to: today)
        var advanced: [String: HKQueryAnchor] = [:]
        do {
            var connected = Set<HealthTopic>()
            for topic in HealthTopic.allCases where await access(topic, in: files) == .connected {
                connected.insert(topic)
            }
            for topic in HealthTopic.allCases where connected.contains(topic) {
                for metric in metrics(topic) where metric.needs.isSubset(of: connected) {
                    var days = Set<Date>()
                    var deleted = false
                    for type in metric.watch {
                        let key = metric.anchorKey(type)
                        let change = try await changedDays(type, after: anchors.load(key), since: since)
                        advanced[key] = change.anchor
                        days.formUnion(change.days)
                        deleted = deleted || change.deleted
                    }
                    if metric.nightFiled {
                        // A sample late on one day can fall in the night that ends on the next.
                        days.formUnion(days.map { HealthDay.add(1, to: $0) }.filter { $0 <= today })
                    }
                    guard var lo = days.min(), var hi = days.max() else {
                        if !deleted { continue }
                        try await rewrite(metric, from: since, through: today, into: &daily)
                        continue
                    }
                    if deleted { (lo, hi) = (since, today) }
                    try await rewrite(metric, from: lo, through: hi, into: &daily)
                }
            }
        } catch {
            if (error as? HKError)?.code == .errorDatabaseInaccessible { refreshOnUnlock(files) }
            // Keep the file and the anchors as they were.
            return
        }
        file.write(daily)
        guard file.read(HealthDaily.self) == daily else { return }
        for (id, anchor) in advanced { anchors.save(anchor, id) }
    }

    /// Replaces `metric`'s values for every day in `[lo, hi]`, so a day whose samples are gone loses its value.
    private func rewrite(_ metric: Metric, from lo: Date, through hi: Date, into daily: inout HealthDaily) async throws {
        let end = HealthDay.add(1, to: hi)
        let values = try await metric.read(lo, end)
        var day = lo
        while day < end {
            let key = HealthDay.key(day)
            var row = daily.days[key] ?? [:]
            for id in metric.owns { row[id] = values[key]?[id] }
            daily.days[key] = row.isEmpty ? nil : row
            day = HealthDay.add(1, to: day)
        }
    }

    /// Health's store is unreadable while the phone is locked; a delivery that arrived then is read at unlock.
    private func refreshOnUnlock(_ files: HealthFiles) {
        refreshing.withLock {
            guard unlockWait == nil else { return }
            unlockWait = NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: nil
            ) { [weak self] _ in
                guard let self else { return }
                if let token = self.refreshing.withLock({ () -> NSObjectProtocol? in
                    defer { self.unlockWait = nil }
                    return self.unlockWait
                }) {
                    NotificationCenter.default.removeObserver(token)
                }
                Task {
                    await self.refresh(files)
                    await self.observe(files)
                }
            }
        }
    }

    // MARK: Background delivery

    /// Started by Health on a locked phone, the asked topics cannot be read: what the last run set up keeps waking the
    /// app, and `refreshOnUnlock` comes back here.
    func observe(_ files: HealthFiles) async {
        guard HKHealthStore.isHealthDataAvailable(), files.daily != nil, files.asked?.heldByLock != true else { return }
        var connected = Set<HealthTopic>()
        for topic in HealthTopic.allCases where await access(topic, in: files) == .connected {
            connected.insert(topic)
        }
        var types: [String: HKSampleType] = [:]
        for topic in HealthTopic.allCases where connected.contains(topic) {
            for metric in metrics(topic) where metric.needs.isSubset(of: connected) {
                for type in metric.watch { types[type.identifier] = type }
            }
        }
        let stale = observing.withLock { () -> [HKObserverQuery] in
            defer {
                observers = []
                observedUid = files.uid
            }
            return observers
        }
        for query in stale { store.stop(query) }
        // Another account's topics must not keep waking the app.
        try? await store.disableAllBackgroundDelivery()

        var started: [HKObserverQuery] = []
        for type in types.values {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, done, error in
                let finish = Completion(call: done)
                guard let self, error == nil else {
                    finish.call()
                    return
                }
                Task {
                    await self.refresh(files)
                    finish.call()
                }
            }
            store.execute(query)
            started.append(query)
            try? await store.enableBackgroundDelivery(for: type, frequency: .immediate)
        }
        let superseded = observing.withLock { () -> Bool in
            guard observedUid == files.uid else { return true }
            observers += started
            return false
        }
        if superseded { for query in started { store.stop(query) } }
    }

    /// The local days touched by samples added or deleted since `anchor`, in batches so a first read of years of
    /// heart rate never sits in memory at once.
    private func changedDays(_ type: HKSampleType, after anchor: HKQueryAnchor?, since: Date) async throws
        -> (days: Set<Date>, anchor: HKQueryAnchor?, deleted: Bool)
    {
        let now = Date()
        let window = HKQuery.predicateForSamples(withStart: since, end: nil)
        var days = Set<Date>()
        var cursor = anchor
        var deleted = false
        while true {
            let query = HKAnchoredObjectQueryDescriptor(
                predicates: [.sample(type: type, predicate: window)], anchor: cursor, limit: 5000)
            let result = try await query.result(for: store)
            for sample in result.addedSamples {
                var day = HealthDay.start(max(sample.startDate, since))
                let last = HealthDay.start(min(sample.endDate, now))
                while day <= last {
                    days.insert(day)
                    day = HealthDay.add(1, to: day)
                }
            }
            if !result.deletedObjects.isEmpty { deleted = true }
            cursor = result.newAnchor
            if result.addedSamples.count + result.deletedObjects.count < 5000 { break }
        }
        // A first read has nothing to have deleted from.
        return (days, cursor, deleted && anchor != nil)
    }

    // MARK: Metrics, by metric id (inputs-inventory.md section 7)

    private struct Metric {
        let id: String
        /// The sample types whose changes can move this metric's values.
        let watch: [HKSampleType]
        let owns: [String]
        /// Topics besides its own that must be connected before it is read.
        var needs: Set<HealthTopic> = []
        /// Filed under the day a night ends.
        var nightFiled = false
        /// Each day's values in `[from, to)`, by day key then metric id.
        let read: (Date, Date) async throws -> [String: [String: Double]]

        init(
            id: String, type: HKSampleType, also: [HKSampleType] = [], owns: [String], needs: Set<HealthTopic> = [],
            nightFiled: Bool = false, read: @escaping (Date, Date) async throws -> [String: [String: Double]]
        ) {
            self.id = id
            watch = [type] + also
            self.owns = owns
            self.needs = needs
            self.nightFiled = nightFiled
            self.read = read
        }

        /// The first type keeps the bare id, so anchors saved before a metric gained types still apply.
        func anchorKey(_ type: HKSampleType) -> String {
            type == watch[0] ? id : "\(id).\(type.identifier)"
        }
    }

    private func metrics(_ topic: HealthTopic) -> [Metric] {
        switch topic {
        case .sleep:
            [
                sleep(),
                quantity("appleSleepingWristTemperature", .appleSleepingWristTemperature, .degreeCelsius(), .discreteAverage),
                quantity("respiratoryRate", .respiratoryRate, .count().unitDivided(by: .minute()), .discreteAverage),
            ]
        case .heart:
            [
                quantity("heartRate", .heartRate, .count().unitDivided(by: .minute()), .discreteAverage),
                sleepingHeartRate(),
                quantity("heartRateVariabilitySDNN", .heartRateVariabilitySDNN, .secondUnit(with: .milli), .discreteAverage),
                quantity("restingHeartRate", .restingHeartRate, .count().unitDivided(by: .minute()), .discreteAverage),
                quantity("oxygenSaturation", .oxygenSaturation, .percent(), .discreteAverage),
                quantity("vo2Max", .vo2Max, HKUnit(from: "ml/kg*min"), .discreteAverage),
            ]
        case .activity:
            [
                quantity("stepCount", .stepCount, .count(), .cumulativeSum),
                quantity("activeEnergyBurned", .activeEnergyBurned, .kilocalorie(), .cumulativeSum),
            ]
        case .workouts: [workouts()]
        case .body:
            [
                quantity("bodyMass", .bodyMass, .gramUnit(with: .kilo), .discreteAverage),
                quantity("bodyFatPercentage", .bodyFatPercentage, .percent(), .discreteAverage),
                quantity("height", .height, .meter(), .discreteAverage),
            ]
        case .mindful: [mindful()]
        case .stateOfMind: [stateOfMind()]
        case .cycle: [cycle()]
        }
    }

    private func quantity(
        _ id: String, _ identifier: HKQuantityTypeIdentifier, _ unit: HKUnit, _ option: HKStatisticsOptions
    ) -> Metric {
        let type = HKQuantityType(identifier)
        return Metric(id: id, type: type, owns: [id]) { [store] from, to in
            let query = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: from, end: to)),
                options: option, anchorDate: from, intervalComponents: DateComponents(day: 1))
            let collection = try await query.result(for: store)
            var out: [String: [String: Double]] = [:]
            collection.enumerateStatistics(from: from, to: to) { stats, _ in
                let q = option == .cumulativeSum ? stats.sumQuantity() : stats.averageQuantity()
                if let q { out[HealthDay.key(stats.startDate), default: [:]][id] = q.doubleValue(for: unit) }
            }
            return out
        }
    }

    /// Minutes per stage, filed under the day the night ends; onset and end of sleep in minutes from that midnight.
    private func sleep() -> Metric {
        let type = HKCategoryType(.sleepAnalysis)
        let ids = ["sleepInBed", "sleepAsleep", "sleepAwake", "sleepCore", "sleepDeep", "sleepREM", "sleepOnset", "sleepEnd"]
        return Metric(id: "sleep", type: type, owns: ids, nightFiled: true) { [store] from, to in
            // A night that ends on `from` began the evening before.
            let start = from.addingTimeInterval(-18 * 3600)
            let query = HKSampleQueryDescriptor(
                predicates: [.categorySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: to))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            var out: [String: [String: Double]] = [:]
            for sample in try await query.result(for: store) where sample.endDate >= from && sample.endDate < to {
                let day = HealthDay.start(sample.endDate)
                let key = HealthDay.key(day)
                let minutes = sample.endDate.timeIntervalSince(sample.startDate) / 60
                var row = out[key] ?? [:]
                let value = HKCategoryValueSleepAnalysis(rawValue: sample.value)
                let stage: String? =
                    switch value {
                    case .inBed: "sleepInBed"
                    case .awake: "sleepAwake"
                    case .asleepCore: "sleepCore"
                    case .asleepDeep: "sleepDeep"
                    case .asleepREM: "sleepREM"
                    default: nil
                    }
                if let stage { row[stage, default: 0] += minutes }
                if let value, HKCategoryValueSleepAnalysis.allAsleepValues.contains(value) {
                    row["sleepAsleep", default: 0] += minutes
                    let onset = sample.startDate.timeIntervalSince(day) / 60
                    let end = sample.endDate.timeIntervalSince(day) / 60
                    row["sleepOnset"] = min(row["sleepOnset"] ?? onset, onset)
                    row["sleepEnd"] = max(row["sleepEnd"] ?? end, end)
                }
                out[key] = row
            }
            return out
        }
    }

    /// Mean heart rate inside the night's asleep spans, filed under the day the night ends.
    private func sleepingHeartRate() -> Metric {
        let heart = HKQuantityType(.heartRate)
        let sleep = HKCategoryType(.sleepAnalysis)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        return Metric(
            id: "sleepingHeartRate", type: heart, also: [sleep], owns: ["sleepingHeartRate"], needs: [.sleep],
            nightFiled: true
        ) { [store] from, to in
            let query = HKSampleQueryDescriptor(
                predicates: [
                    .categorySample(
                        type: sleep,
                        predicate: HKQuery.predicateForSamples(withStart: from.addingTimeInterval(-18 * 3600), end: to))
                ],
                sortDescriptors: [SortDescriptor(\.startDate)])
            var spans: [String: [NSPredicate]] = [:]
            for sample in try await query.result(for: store) where sample.endDate >= from && sample.endDate < to {
                guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value),
                    HKCategoryValueSleepAnalysis.allAsleepValues.contains(value)
                else { continue }
                spans[HealthDay.key(HealthDay.start(sample.endDate)), default: []].append(
                    HKQuery.predicateForSamples(withStart: sample.startDate, end: sample.endDate, options: .strictStartDate))
            }
            var out: [String: [String: Double]] = [:]
            // One statistics query a night keeps a first read of years of heart rate out of memory.
            for (key, night) in spans {
                let stats = try await HKStatisticsQueryDescriptor(
                    predicate: .quantitySample(type: heart, predicate: NSCompoundPredicate(orPredicateWithSubpredicates: night)),
                    options: .discreteAverage
                ).result(for: store)
                if let mean = stats?.averageQuantity() { out[key] = ["sleepingHeartRate": mean.doubleValue(for: bpm)] }
            }
            return out
        }
    }

    private func workouts() -> Metric {
        Metric(id: "workoutMinutes", type: HKObjectType.workoutType(), owns: ["workoutMinutes"]) { [store] from, to in
            let query = HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForSamples(withStart: from, end: to))], sortDescriptors: [])
            var out: [String: [String: Double]] = [:]
            for workout in try await query.result(for: store) {
                out[HealthDay.key(workout.startDate), default: [:]]["workoutMinutes", default: 0] += workout.duration / 60
            }
            return out
        }
    }

    private func mindful() -> Metric {
        let type = HKCategoryType(.mindfulSession)
        return Metric(id: "mindfulMinutes", type: type, owns: ["mindfulMinutes"]) { [store] from, to in
            let query = HKSampleQueryDescriptor(
                predicates: [.categorySample(type: type, predicate: HKQuery.predicateForSamples(withStart: from, end: to))],
                sortDescriptors: [])
            var out: [String: [String: Double]] = [:]
            for sample in try await query.result(for: store) {
                out[HealthDay.key(sample.startDate), default: [:]]["mindfulMinutes", default: 0] +=
                    sample.endDate.timeIntervalSince(sample.startDate) / 60
            }
            return out
        }
    }

    /// The day's mean valence, from other apps only: Penchant's own samples are never read back as an outcome.
    private func stateOfMind() -> Metric {
        Metric(id: "moodValence", type: HKObjectType.stateOfMindType(), owns: ["moodValence"]) { [store] from, to in
            let query = HKSampleQueryDescriptor(
                predicates: [.stateOfMind(HKQuery.predicateForSamples(withStart: from, end: to))], sortDescriptors: [])
            let own = HKSource.default().bundleIdentifier
            var sums: [String: (Double, Double)] = [:]
            for sample in try await query.result(for: store)
            where !sample.sourceRevision.source.bundleIdentifier.hasPrefix(own) {
                let key = HealthDay.key(sample.startDate)
                let (total, count) = sums[key] ?? (0, 0)
                sums[key] = (total + sample.valence, count + 1)
            }
            return sums.mapValues { ["moodValence": $0.0 / $0.1] }
        }
    }

    /// Days only: 1 where any flow was logged. Never an amount.
    private func cycle() -> Metric {
        let type = HKCategoryType(.menstrualFlow)
        return Metric(id: "menstrualFlow", type: type, owns: ["menstrualFlow"]) { [store] from, to in
            let query = HKSampleQueryDescriptor(
                predicates: [.categorySample(type: type, predicate: HKQuery.predicateForSamples(withStart: from, end: to))],
                sortDescriptors: [])
            var out: [String: [String: Double]] = [:]
            for sample in try await query.result(for: store)
            where sample.value != HKCategoryValueVaginalBleeding.none.rawValue {
                out[HealthDay.key(sample.startDate), default: [:]]["menstrualFlow"] = 1
            }
            return out
        }
    }
}

/// HealthKit's observer completion, carried into the refresh that answers it.
private struct Completion: @unchecked Sendable {
    let call: () -> Void
}

/// Query anchors per account in Caches, which iCloud never backs up.
private struct AnchorStore {
    let directory: URL

    init(uid: String) {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appending(path: "health-anchors").appending(path: uid)
    }

    func load(_ id: String) -> HKQueryAnchor? {
        guard let data = try? Data(contentsOf: directory.appending(path: id)) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }

    func save(_ anchor: HKQueryAnchor, _ id: String) {
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: directory.appending(path: id), options: .atomic)
    }

    func dropAll() { try? FileManager.default.removeItem(at: directory) }
}

/// Local calendar days.
private enum HealthDay {
    static func start(_ date: Date) -> Date { Calendar.current.startOfDay(for: date) }
    static func add(_ days: Int, to date: Date) -> Date { Calendar.current.date(byAdding: .day, value: days, to: date)! }
    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
