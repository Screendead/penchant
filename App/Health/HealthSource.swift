import Foundation
@preconcurrency import HealthKit

/// Apple Health on the phone: the only file that imports HealthKit. Readings go to the sealed `health-daily`
/// device file and never leave the device. Nothing is written to Health here.
final class HealthSource: HealthReading, @unchecked Sendable {
    private let store = HKHealthStore()
    private let refreshing = NSLock()
    private var busy = false

    /// A first sync reads this far back.
    static let lookbackDays = 730
    /// On a deletion HealthKit gives only the sample's id, so these last days are read again.
    static let deletionDays = 14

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

    func connect(_ topic: HealthTopic, in files: HealthFiles) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        do {
            try await store.requestAuthorization(toShare: [], read: Self.types(topic))
        } catch {
            return false
        }
        if let file = files.asked {
            file.write(Self.asked(files).union([topic]).map(\.rawValue).sorted())
        }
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

    // MARK: The daily file

    func refresh(_ files: HealthFiles) async {
        guard HKHealthStore.isHealthDataAvailable(), let file = files.daily else { return }
        let claimed = refreshing.withLock { () -> Bool in
            if busy { return false }
            busy = true
            return true
        }
        guard claimed else { return }
        defer { refreshing.withLock { busy = false } }

        let anchors = AnchorStore(uid: files.uid)
        var daily: HealthDaily
        if let held = file.read(HealthDaily.self) {
            daily = held
        } else {
            // Anchors without their file would skip everything already read.
            anchors.dropAll()
            daily = HealthDaily()
        }
        var advanced: [String: HKQueryAnchor] = [:]
        do {
            for topic in HealthTopic.allCases {
                guard await access(topic, in: files) == .connected else { continue }
                for metric in metrics(topic) {
                    let (days, anchor) = try await changedDays(metric.type, after: anchors.load(metric.id))
                    advanced[metric.id] = anchor
                    guard let lo = days.min(), let hi = days.max() else { continue }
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
            }
        } catch {
            // Locked phone or a refused read: keep the file and the anchors as they were.
            return
        }
        file.write(daily)
        guard file.read(HealthDaily.self) == daily else { return }
        for (id, anchor) in advanced { anchors.save(anchor, id) }
    }

    /// The local days touched by samples added or deleted since `anchor`, in batches so a first read of years of
    /// heart rate never sits in memory at once.
    private func changedDays(_ type: HKSampleType, after anchor: HKQueryAnchor?) async throws -> (Set<Date>, HKQueryAnchor?) {
        let now = Date()
        let since = HealthDay.add(-Self.lookbackDays, to: HealthDay.start(now))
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
        if deleted {
            for back in 0..<Self.deletionDays { days.insert(HealthDay.add(-back, to: HealthDay.start(now))) }
        }
        return (days, cursor)
    }

    // MARK: Metrics, by metric id (inputs-inventory.md section 7)

    private struct Metric {
        let id: String
        let type: HKSampleType
        let owns: [String]
        /// Each day's values in `[from, to)`, by day key then metric id.
        let read: (Date, Date) async throws -> [String: [String: Double]]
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
        return Metric(id: "sleep", type: type, owns: ids) { [store] from, to in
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
