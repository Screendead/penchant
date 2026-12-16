import Flutter
import HealthKit

// The Dart side is lib/insights/health_source.dart for reading and
// lib/health_write/health_write.dart for writing. What it reads goes back to
// Dart and nowhere else. It writes only the person's own entries of the
// habits they chose, as alcoholic drinks or caffeine, and reads neither type.
// Days cross the channel as local "yyyy-MM-dd" strings so that neither side's
// time zone or a DST change can move a value to another day.
enum HealthChannel {
  static let channelName = "com.screendead.penchant/health"
  private static let store = HKHealthStore()

  private enum Window {
    // Local midnight to midnight.
    case day
    // Noon to noon, keyed by the day it ends on, like the sleep metrics.
    case night
  }

  private struct Statistic {
    let type: HKQuantityType
    let unit: HKUnit
    let options: HKStatisticsOptions
    var window = Window.day
  }

  private static func statistic(_ metric: String) -> Statistic? {
    let average = HKStatisticsOptions.discreteAverage
    let sum = HKStatisticsOptions.cumulativeSum
    let perMinute = HKUnit.count().unitDivided(by: .minute())
    switch metric {
    case "heartRateVariabilitySDNN":
      return Statistic(
        type: HKQuantityType(.heartRateVariabilitySDNN), unit: .secondUnit(with: .milli), options: average)
    case "restingHeartRate":
      return Statistic(type: HKQuantityType(.restingHeartRate), unit: perMinute, options: average)
    case "respiratoryRate":
      return Statistic(type: HKQuantityType(.respiratoryRate), unit: perMinute, options: average, window: .night)
    case "oxygenSaturation":
      return Statistic(type: HKQuantityType(.oxygenSaturation), unit: .percent(), options: average)
    case "appleSleepingWristTemperature":
      guard #available(iOS 16.0, *) else { return nil }
      return Statistic(
        type: HKQuantityType(.appleSleepingWristTemperature), unit: .degreeCelsius(), options: average,
        window: .night)
    case "stepCount":
      return Statistic(type: HKQuantityType(.stepCount), unit: .count(), options: sum)
    case "activeEnergyBurned":
      return Statistic(type: HKQuantityType(.activeEnergyBurned), unit: .kilocalorie(), options: sum)
    case "vo2Max":
      // Train's coach alone reads it, as a trend, while the person shares
      // Health with the coach (docs/architecture/training.md).
      let mlPerKgMinute = HKUnit.literUnit(with: .milli).unitDivided(
        by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute()))
      return Statistic(type: HKQuantityType(.vo2Max), unit: mlPerKgMinute, options: average)
    case "bodyMass":
      // Train's coach alone reads it, as a weekly trend, while the person
      // shares Health with the coach.
      return Statistic(type: HKQuantityType(.bodyMass), unit: .gramUnit(with: .kilo), options: average)
    case "bodyFatPercentage":
      // A smart scale's estimate, for Train's weight page, and for the coach
      // only while the person shares Health with it at the words naming it.
      // A fraction, 0 to 1.
      return Statistic(type: HKQuantityType(.bodyFatPercentage), unit: .percent(), options: average)
    case "height":
      // Train's intake alone reads it, to suggest an answer on the device.
      return Statistic(type: HKQuantityType(.height), unit: .meterUnit(with: .centi), options: average)
    default:
      return nil
    }
  }

  private static let quantityMetrics = [
    "heartRateVariabilitySDNN", "restingHeartRate", "respiratoryRate", "oxygenSaturation",
    "appleSleepingWristTemperature", "stepCount", "activeEnergyBurned", "vo2Max", "bodyMass", "height",
    "bodyFatPercentage",
  ]

  // Session types, read as minutes a day (HealthDays.sessionMinuteRows): only
  // each session's start and end, never a workout's type, route or metadata.
  private static func sessionType(_ metric: String) -> HKSampleType? {
    switch metric {
    case "workoutMinutes": return HKObjectType.workoutType()
    case "mindfulMinutes": return HKCategoryType(.mindfulSession)
    default: return nil
    }
  }

  private static let sessionMetrics = ["workoutMinutes", "mindfulMinutes"]

  // State of Mind, iOS 18 and later, read as one valence a day
  // (HealthDays.moodRows): only each log's start, kind and valence, never its
  // labels or associations. Older systems lack the type and read no rows.
  static let moodMetric = "moodValence"

  static var stateOfMindType: HKSampleType? {
    guard #available(iOS 18.0, *) else { return nil }
    return HKSampleType.stateOfMindType()
  }

  // Days with menstrual flow (HealthDays.flowDayRows), for the insights engine
  // to infer cycle phase from and hold fixed; never an outcome or shown.
  private static let menstrualFlow = "menstrualFlow"

  // Raw samples, for the hours around an entry. Units as the daily path's.
  private static func sampleType(_ metric: String) -> (type: HKQuantityType, unit: HKUnit)? {
    switch metric {
    case "heartRate": return (HKQuantityType(.heartRate), HKUnit.count().unitDivided(by: .minute()))
    case "heartRateVariabilitySDNN": return (HKQuantityType(.heartRateVariabilitySDNN), .secondUnit(with: .milli))
    case "respiratoryRate": return (HKQuantityType(.respiratoryRate), HKUnit.count().unitDivided(by: .minute()))
    case "stepCount": return (HKQuantityType(.stepCount), .count())
    default: return nil
    }
  }

  static let maxSamplesPerCall = 20_000
  // HealthSampleMetric.bed: spans rather than readings, one page.
  private static let bedMetric = "bed"
  private static let sleepingHeartRate = "sleepingHeartRate"

  // healthReadTypesVersion in lib/providers/insights_provider.dart counts
  // changes to this set; raise it with each one.
  private static var readTypes: Set<HKObjectType> {
    var types: Set<HKObjectType> = [HKCategoryType(.sleepAnalysis), HKQuantityType(.heartRate)]
    for metric in quantityMetrics {
      if let s = statistic(metric) { types.insert(s.type) }
    }
    for metric in sessionMetrics {
      if let type = sessionType(metric) { types.insert(type) }
    }
    types.insert(HKCategoryType(.menstrualFlow))
    for type in distanceTypes { types.insert(type) }
    if let type = stateOfMindType { types.insert(type) }
    return types
  }

  // The quantity types Penchant writes, never in readTypes: Insights must not
  // read its own entries back as a Health outcome. State of Mind, the one
  // written type that is also read, is filtered by source on the read
  // (HealthDays.ownMood) instead.
  private static func writeType(_ kind: String) -> (type: HKQuantityType, unit: HKUnit)? {
    switch kind {
    case "alcohol": return (HKQuantityType(.numberOfAlcoholicBeverages), .count())
    case "caffeine": return (HKQuantityType(.dietaryCaffeine), .gramUnit(with: .milli))
    default: return nil
    }
  }

  private static let habitKey = "PenchantHabit"

  @available(iOS 18.0, *)
  private static func stateOfMindLabel(_ name: String) -> HKStateOfMind.Label? {
    switch name {
    case "amazed": return .amazed
    case "amused": return .amused
    case "angry": return .angry
    case "anxious": return .anxious
    case "ashamed": return .ashamed
    case "brave": return .brave
    case "calm": return .calm
    case "content": return .content
    case "disappointed": return .disappointed
    case "discouraged": return .discouraged
    case "disgusted": return .disgusted
    case "embarrassed": return .embarrassed
    case "excited": return .excited
    case "frustrated": return .frustrated
    case "grateful": return .grateful
    case "guilty": return .guilty
    case "happy": return .happy
    case "hopeless": return .hopeless
    case "irritated": return .irritated
    case "jealous": return .jealous
    case "joyful": return .joyful
    case "lonely": return .lonely
    case "passionate": return .passionate
    case "peaceful": return .peaceful
    case "proud": return .proud
    case "relieved": return .relieved
    case "sad": return .sad
    case "scared": return .scared
    case "stressed": return .stressed
    case "surprised": return .surprised
    case "worried": return .worried
    case "annoyed": return .annoyed
    case "confident": return .confident
    case "drained": return .drained
    case "hopeful": return .hopeful
    case "indifferent": return .indifferent
    case "overwhelmed": return .overwhelmed
    case "satisfied": return .satisfied
    default: return nil
    }
  }

  // Deletes the State of Mind samples this app saved that match predicate,
  // when it may write them; nothing to do below iOS 18 or without access.
  private static func deleteOwnMoods(_ predicate: NSPredicate?, _ result: @escaping FlutterResult) {
    guard #available(iOS 18.0, *) else {
      result(nil)
      return
    }
    let type = HKSampleType.stateOfMindType()
    guard store.authorizationStatus(for: type) == .sharingAuthorized else {
      result(nil)
      return
    }
    let own = HKQuery.predicateForObjects(from: HKSource.default())
    let match = predicate.map { NSCompoundPredicate(andPredicateWithSubpredicates: [$0, own]) } ?? own
    store.deleteObjects(of: type, predicate: match) { _, _, error in
      DispatchQueue.main.async {
        if let error { result(flutterError(error)) } else { result(nil) }
      }
    }
  }

  // HealthKit deletes only samples this app saved; the source predicate says
  // so outright. Types never allowed are skipped, since deleting needs share
  // access.
  private static func deleteOwn(_ predicate: NSPredicate, _ result: @escaping FlutterResult) {
    let own = NSCompoundPredicate(andPredicateWithSubpredicates: [
      predicate, HKQuery.predicateForObjects(from: HKSource.default()),
    ])
    let types = HealthDays.writeKinds.sorted().compactMap { writeType($0)?.type }
      .filter { store.authorizationStatus(for: $0) == .sharingAuthorized }
    let group = DispatchGroup()
    var failure: Error?
    for type in types {
      group.enter()
      store.deleteObjects(of: type, predicate: own) { _, _, error in
        DispatchQueue.main.async {
          if let error, failure == nil { failure = error }
          group.leave()
        }
      }
    }
    group.notify(queue: .main) {
      if let failure { result(flutterError(failure)) } else { result(nil) }
    }
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard HKHealthStore.isHealthDataAvailable() else {
        result(FlutterError(code: "unavailable", message: "Health data is unavailable on this device", details: nil))
        return
      }
      switch call.method {
      case "isAvailable":
        result(true)
      case "requestWrite":
        guard let kind = (call.arguments as? [String: Any])?["kind"] as? String, let write = writeType(kind) else {
          result(FlutterError(code: "bad-arguments", message: "requestWrite takes kind", details: nil))
          return
        }
        // Succeeds whether or not the person allowed it; the share status,
        // which HealthKit does tell an app, says which.
        store.requestAuthorization(toShare: [write.type], read: []) { _, error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "authorization-failed", message: error.localizedDescription, details: nil))
            } else {
              result(store.authorizationStatus(for: write.type) == .sharingAuthorized)
            }
          }
        }
      case "writeEntry":
        guard let entry = HealthDays.entryWrite(call.arguments), let write = writeType(entry.kind) else {
          result(FlutterError(code: "bad-arguments", message: "writeEntry takes a well-formed entry", details: nil))
          return
        }
        guard store.authorizationStatus(for: write.type) == .sharingAuthorized else {
          result(false)
          return
        }
        // A sample with this sync identifier and a lower version is replaced.
        let sample = HKQuantitySample(
          type: write.type, quantity: HKQuantity(unit: write.unit, doubleValue: entry.value),
          start: entry.at, end: entry.at,
          metadata: [
            HKMetadataKeySyncIdentifier: entry.syncID,
            HKMetadataKeySyncVersion: NSNumber(value: entry.version),
            habitKey: entry.habit,
          ])
        store.save(sample) { success, error in
          DispatchQueue.main.async {
            if let error { result(flutterError(error)) } else { result(success) }
          }
        }
      case "deleteEntry":
        let syncID = (call.arguments as? [String: Any])?["syncID"]
        guard HealthDays.isID(syncID, HealthDays.entryPrefix), let syncID = syncID as? String else {
          result(FlutterError(code: "bad-arguments", message: "deleteEntry takes syncID", details: nil))
          return
        }
        deleteOwn(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [syncID]), result)
      case "deleteHabit":
        let habit = (call.arguments as? [String: Any])?["habit"]
        guard HealthDays.isID(habit, HealthDays.habitPrefix), let habit = habit as? String else {
          result(FlutterError(code: "bad-arguments", message: "deleteHabit takes habit", details: nil))
          return
        }
        deleteOwn(HKQuery.predicateForObjects(withMetadataKey: habitKey, allowedValues: [habit]), result)
      case "stateOfMindAvailable":
        if #available(iOS 18.0, *) { result(true) } else { result(false) }
      case "requestMoodWrite":
        guard #available(iOS 18.0, *) else {
          result(false)
          return
        }
        let type = HKSampleType.stateOfMindType()
        store.requestAuthorization(toShare: [type], read: []) { _, error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "authorization-failed", message: error.localizedDescription, details: nil))
            } else {
              result(store.authorizationStatus(for: type) == .sharingAuthorized)
            }
          }
        }
      case "writeMood":
        guard #available(iOS 18.0, *) else {
          result(false)
          return
        }
        guard let mood = HealthDays.moodWrite(call.arguments) else {
          result(FlutterError(code: "bad-arguments", message: "writeMood takes a well-formed mood", details: nil))
          return
        }
        let type = HKSampleType.stateOfMindType()
        guard store.authorizationStatus(for: type) == .sharingAuthorized else {
          result(false)
          return
        }
        // A sample with this sync identifier and a lower version is replaced.
        let sample = HKStateOfMind(
          date: mood.at, kind: mood.daily ? .dailyMood : .momentaryEmotion, valence: mood.valence,
          labels: mood.labels.compactMap(stateOfMindLabel), associations: [],
          metadata: [
            HKMetadataKeySyncIdentifier: mood.syncID,
            HKMetadataKeySyncVersion: NSNumber(value: mood.version),
          ])
        store.save(sample) { success, error in
          DispatchQueue.main.async {
            if let error { result(flutterError(error)) } else { result(success) }
          }
        }
      case "deleteMood":
        let syncID = (call.arguments as? [String: Any])?["syncID"]
        guard HealthDays.isID(syncID, HealthDays.moodPrefix), let syncID = syncID as? String else {
          result(FlutterError(code: "bad-arguments", message: "deleteMood takes syncID", details: nil))
          return
        }
        deleteOwnMoods(
          HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [syncID]), result)
      case "deleteMoods":
        deleteOwnMoods(nil, result)
      case "requestAuthorization":
        // Completes the same way whether the person allowed or refused each
        // type: HealthKit does not tell an app that read access was denied.
        store.requestAuthorization(toShare: [], read: readTypes) { success, error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "authorization-failed", message: error.localizedDescription, details: nil))
            } else {
              if success { Sync.reset() }
              result(success)
            }
          }
        }
      case "changes":
        guard let args = call.arguments as? [String: Any], let metrics = args["metrics"] as? [String] else {
          result(FlutterError(code: "bad-arguments", message: "changes takes metrics", details: nil))
          return
        }
        Sync.changes(metrics: metrics) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let changes): result(changes)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
      case "changesHandled":
        guard let args = call.arguments as? [String: Any], let generation = (args["generation"] as? NSNumber)?.intValue
        else {
          result(FlutterError(code: "bad-arguments", message: "changesHandled takes generation", details: nil))
          return
        }
        Sync.handled(generation: generation)
        result(nil)
      case "requestStatus":
        // .shouldRequest once readTypes holds a type the person was never
        // asked about; the sheet then shows only those types.
        store.getRequestStatusForAuthorization(toShare: [], read: readTypes) { status, error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "status-failed", message: error.localizedDescription, details: nil))
              return
            }
            switch status {
            case .shouldRequest: result("shouldRequest")
            case .unnecessary: result("unnecessary")
            default: result("unknown")
            }
          }
        }
      case "workoutReadStatus":
        // A sheet answered before workouts joined readTypes, or one that
        // never showed, leaves them unasked: reads then return only
        // Penchant's own.
        store.getRequestStatusForAuthorization(toShare: [], read: [HKObjectType.workoutType()]) { status, error in
          DispatchQueue.main.async {
            if error != nil {
              result("unknown")
              return
            }
            switch status {
            case .shouldRequest: result("shouldRequest")
            case .unnecessary: result("unnecessary")
            default: result("unknown")
            }
          }
        }
      case "dailyValues":
        guard let args = call.arguments as? [String: Any],
          let metrics = args["metrics"] as? [String],
          let start = HealthDays.day(args["start"], calendar), let end = HealthDays.day(args["end"], calendar),
          start <= end
        else {
          result(FlutterError(code: "bad-arguments", message: "dailyValues takes metrics, start and end", details: nil))
          return
        }
        guard start < end else {
          result([])
          return
        }
        dailyValues(metrics: Set(metrics), start: start, end: end) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let rows): result(rows)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
      case "samples":
        guard let args = call.arguments as? [String: Any],
          let metric = args["metric"] as? String, metric == bedMetric || sampleType(metric) != nil,
          let from = (args["start"] as? NSNumber)?.int64Value, let to = (args["end"] as? NSNumber)?.int64Value,
          let limit = (args["limit"] as? NSNumber)?.intValue, limit >= 1, limit <= maxSamplesPerCall
        else {
          result(
            FlutterError(code: "bad-arguments", message: "samples takes metric, start, end and limit", details: nil))
          return
        }
        guard from < to else {
          result(["samples": FlutterStandardTypedData(float64: Data()), "next": NSNull()])
          return
        }
        let reply: (Result<[String: Any], Error>) -> Void = { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let page): result(page)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
        if let type = sampleType(metric) {
          samples(type: type, from: from, to: to, limit: limit, completion: reply)
        } else {
          bedSpans(from: from, to: to, completion: reply)
        }
      case "workoutDistance":
        guard let args = call.arguments as? [String: Any],
          let from = (args["start"] as? NSNumber)?.int64Value, let to = (args["end"] as? NSNumber)?.int64Value,
          from < to
        else {
          result(FlutterError(code: "bad-arguments", message: "workoutDistance takes start and end", details: nil))
          return
        }
        workoutDistance(from: from, to: to) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let metres): result(metres)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
      case "workouts":
        guard let args = call.arguments as? [String: Any],
          let from = (args["start"] as? NSNumber)?.int64Value, let to = (args["end"] as? NSNumber)?.int64Value,
          from < to
        else {
          result(FlutterError(code: "bad-arguments", message: "workouts takes start and end", details: nil))
          return
        }
        workouts(from: from, to: to) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let rows): result(rows)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
      case "workoutSpans":
        guard let args = call.arguments as? [String: Any],
          let from = (args["start"] as? NSNumber)?.int64Value, let to = (args["end"] as? NSNumber)?.int64Value,
          from < to, to - from <= 8 * 86_400_000
        else {
          result(FlutterError(code: "bad-arguments", message: "workoutSpans takes start and end", details: nil))
          return
        }
        workoutSpans(from: from, to: to) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let rows): result(rows)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
      case "heartRateSeries":
        let args = call.arguments as? [String: Any]
        let seconds = (args?["seconds"] as? NSNumber)?.int64Value ?? 0
        guard let from = (args?["start"] as? NSNumber)?.int64Value,
          let to = (args?["end"] as? NSNumber)?.int64Value, from < to, seconds >= minHeartBucketSeconds,
          seconds <= 3600, (to - from + seconds * 1000 - 1) / (seconds * 1000) <= maxHeartBuckets
        else {
          result(FlutterError(code: "bad-arguments", message: "\(call.method) takes start and end", details: nil))
          return
        }
        heartRateSeries(from: from, to: to, seconds: Int(seconds)) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let data): result(data)
            case .failure(let error): result(flutterError(error))
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // Train's ledger of training outside the plan: every workout that started
  // in the range, oldest first, as ["start": ms, "end": ms, "activity": word,
  // "metres"?, "avgHr"?]. No limit: a capped oldest-first read dropped the
  // newest, the ones the coach is asked about. Read on the device; the coach
  // sees it only while Health is shared with it. Every type read here is
  // already in readTypes.
  private static func workouts(
    from: Int64, to: Int64, completion: @escaping (Result<[[String: Any]], Error>) -> Void
  ) {
    let start = Date(timeIntervalSince1970: Double(from) / 1000)
    let end = Date(timeIntervalSince1970: Double(to) / 1000)
    let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
    let query = HKSampleQuery(
      sampleType: HKObjectType.workoutType(), predicate: predicate, limit: HKObjectQueryNoLimit,
      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
    ) { _, samples, error in
      if let error {
        if isNoData(error) { completion(.success([])) } else { completion(.failure(error)) }
        return
      }
      var rows: [[String: Any]] = []
      for case let workout as HKWorkout in samples ?? [] {
        var row: [String: Any] = [
          "start": Int64(workout.startDate.timeIntervalSince1970 * 1000),
          "end": Int64(workout.endDate.timeIntervalSince1970 * 1000),
          "activity": activityWord(workout.workoutActivityType),
        ]
        // A Train session run from the Penchant watch app, not training
        // outside the plan.
        if TrainWorkoutMark.session(of: workout) != nil { row["own"] = true }
        if #available(iOS 16.0, *) {
          var metres = 0.0
          for type in distanceTypes {
            metres += workout.statistics(for: type)?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
          }
          if metres > 0 { row["metres"] = metres }
          let bpm = HKUnit.count().unitDivided(by: .minute())
          if let hr = workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: bpm) {
            row["avgHr"] = hr
          }
        } else if let metres = workout.totalDistance?.doubleValue(for: .meter()), metres > 0 {
          row["metres"] = metres
        }
        rows.append(row)
      }
      completion(.success(rows))
    }
    store.execute(query)
  }

  // Train's heart rate against a session's targets: the workouts that
  // started in the range, then one workout's heart rate in buckets.
  // Read on the device only; Dart keeps a summary on the session's sealed log.

  // The finest heart-rate bucket and the most buckets one read returns:
  // the longest session (240 minutes) in 10-second buckets.
  static let minHeartBucketSeconds: Int64 = 5
  static let maxHeartBuckets: Int64 = 1440

  // Oldest first, each ["start": ms, "end": ms] and, for a workout the
  // Penchant watch app saved, "own": true with "session": the Train session's
  // id when the workout carries it (TrainWorkoutMark).
  private static func workoutSpans(
    from: Int64, to: Int64, completion: @escaping (Result<[[String: Any]], Error>) -> Void
  ) {
    let start = Date(timeIntervalSince1970: Double(from) / 1000)
    let end = Date(timeIntervalSince1970: Double(to) / 1000)
    let predicate = NSPredicate(
      format: "%K >= %@ AND %K < %@",
      HKPredicateKeyPathStartDate, start as NSDate, HKPredicateKeyPathStartDate, end as NSDate)
    let query = HKSampleQuery(
      sampleType: HKObjectType.workoutType(), predicate: predicate, limit: 50,
      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
    ) { _, samples, error in
      if let error, !isNoData(error) {
        completion(.failure(error))
        return
      }
      var rows: [[String: Any]] = []
      for case let workout as HKWorkout in samples ?? [] {
        var row: [String: Any] = [
          "start": workout.startDate.timeIntervalSince1970 * 1000,
          "end": workout.endDate.timeIntervalSince1970 * 1000,
        ]
        if let session = TrainWorkoutMark.session(of: workout) {
          row["own"] = true
          if !session.isEmpty { row["session"] = session }
        }
        rows.append(row)
      }
      completion(.success(rows))
    }
    store.execute(query)
  }

  private static func activityWord(_ type: HKWorkoutActivityType) -> String {
    switch type {
    case .running: return "running"
    case .walking: return "walking"
    case .hiking: return "hiking"
    case .cycling: return "cycling"
    case .swimming: return "swimming"
    case .rowing: return "rowing"
    case .elliptical: return "elliptical"
    case .stairClimbing, .stairs: return "stairs"
    case .traditionalStrengthTraining: return "strength training"
    case .functionalStrengthTraining: return "functional strength"
    case .highIntensityIntervalTraining: return "HIIT"
    case .crossTraining: return "cross training"
    case .coreTraining: return "core training"
    case .yoga: return "yoga"
    case .pilates: return "pilates"
    case .dance, .socialDance, .cardioDance: return "dance"
    case .boxing, .kickboxing: return "boxing"
    case .martialArts: return "martial arts"
    case .climbing: return "climbing"
    case .soccer: return "football"
    case .basketball: return "basketball"
    case .tennis: return "tennis"
    case .badminton: return "badminton"
    case .squash: return "squash"
    case .golf: return "golf"
    case .mixedCardio: return "mixed cardio"
    case .flexibility: return "flexibility"
    case .cooldown: return "cooldown"
    default: return "workout"
    }
  }

  // Flat [mean, max, ...] per bucket of the given seconds from start, NaN
  // for a bucket without a reading.
  private static func heartRateSeries(
    from: Int64, to: Int64, seconds: Int, completion: @escaping (Result<FlutterStandardTypedData, Error>) -> Void
  ) {
    let start = Date(timeIntervalSince1970: Double(from) / 1000)
    let end = Date(timeIntervalSince1970: Double(to) / 1000)
    let bpm = HKUnit.count().unitDivided(by: .minute())
    let query = HKStatisticsCollectionQuery(
      quantityType: HKQuantityType(.heartRate),
      quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
      options: [.discreteAverage, .discreteMax], anchorDate: start,
      intervalComponents: DateComponents(second: seconds))
    query.initialResultsHandler = { _, collection, error in
      if let error, !isNoData(error) {
        completion(.failure(error))
        return
      }
      let buckets = Int((Double(to - from) / Double(seconds * 1000)).rounded(.up))
      var flat = [Double](repeating: .nan, count: buckets * 2)
      collection?.enumerateStatistics(from: start, to: end) { stats, _ in
        let i = Int((stats.startDate.timeIntervalSince(start) / Double(seconds)).rounded())
        guard i >= 0, i < buckets else { return }
        if let mean = stats.averageQuantity()?.doubleValue(for: bpm) { flat[2 * i] = mean }
        if let max = stats.maximumQuantity()?.doubleValue(for: bpm) { flat[2 * i + 1] = max }
      }
      completion(.success(FlutterStandardTypedData(float64: flat.withUnsafeBufferPointer { Data(buffer: $0) })))
    }
    store.execute(query)
  }

  // Train's distance medals: the walking, running and cycling distance of the
  // workouts that ended in the range, in metres. Read on the device only.
  private static let distanceTypes = [
    HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
  ]

  private static func workoutDistance(
    from: Int64, to: Int64, completion: @escaping (Result<Double, Error>) -> Void
  ) {
    let start = Date(timeIntervalSince1970: Double(from) / 1000)
    let end = Date(timeIntervalSince1970: Double(to) / 1000)
    let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictEndDate)
    let query = HKSampleQuery(
      sampleType: HKObjectType.workoutType(), predicate: predicate, limit: HKObjectQueryNoLimit,
      sortDescriptors: nil
    ) { _, samples, error in
      if let error {
        if isNoData(error) { completion(.success(0)) } else { completion(.failure(error)) }
        return
      }
      var metres = 0.0
      for case let workout as HKWorkout in samples ?? [] {
        if #available(iOS 16.0, *) {
          for type in distanceTypes {
            metres += workout.statistics(for: type)?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
          }
        } else {
          metres += workout.totalDistance?.doubleValue(for: .meter()) ?? 0
        }
      }
      completion(.success(metres))
    }
    store.execute(query)
  }

  // HealthKit refuses reads while the device is locked, since Health data is
  // protected, and before the authorization sheet has been shown. Either way
  // the caller must not read the silence as a day with no data.
  private static func flutterError(_ error: Error) -> FlutterError {
    let code: String
    switch (error as? HKError)?.code {
    case .errorDatabaseInaccessible: code = "database-inaccessible"
    case .errorAuthorizationNotDetermined: code = "not-determined"
    default: code = "query-failed"
    }
    return FlutterError(code: code, message: error.localizedDescription, details: nil)
  }

  private static func isNoData(_ error: Error) -> Bool {
    (error as? HKError)?.code == .errorNoData
  }

  private static func isNotDetermined(_ error: Error) -> Bool {
    (error as? HKError)?.code == .errorAuthorizationNotDetermined
  }

  private static var calendar: Calendar { Calendar.current }

  // Each row is ["date": "yyyy-MM-dd", "metric": id, "value": Double]. A day
  // with no samples has no row: no data is never a zero. If any query fails,
  // the whole call fails rather than answer with the rows of the others.
  private static func dailyValues(
    metrics: Set<String>, start: Date, end: Date,
    completion: @escaping (Result<[[String: Any]], Error>) -> Void
  ) {
    let group = DispatchGroup()
    let lock = NSLock()
    var rows: [[String: Any]] = []
    var firstError: Error?
    func finish(_ more: [[String: Any]], _ error: Error?) {
      lock.lock()
      if let error, !isNoData(error) {
        if firstError == nil { firstError = error }
      } else {
        rows.append(contentsOf: more)
      }
      lock.unlock()
      group.leave()
    }

    for metric in metrics {
      guard let s = statistic(metric) else { continue }
      let from = s.window == .night ? HealthDays.noon(before: start, calendar) : start
      let to = s.window == .night ? HealthDays.noon(before: end, calendar) : end
      group.enter()
      let query = HKStatisticsCollectionQuery(
        quantityType: s.type,
        quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to),
        options: s.options,
        anchorDate: from,
        intervalComponents: DateComponents(day: 1))
      query.initialResultsHandler = { _, collection, error in
        var found: [[String: Any]] = []
        collection?.enumerateStatistics(from: from, to: to) { stats, _ in
          let quantity = s.options == .cumulativeSum ? stats.sumQuantity() : stats.averageQuantity()
          guard let quantity, stats.startDate < to else { return }
          let date =
            s.window == .night
            ? HealthDays.nightKey(bucketStart: stats.startDate, calendar) : HealthDays.key(stats.startDate, calendar)
          found.append(["date": date, "metric": metric, "value": quantity.doubleValue(for: s.unit)])
        }
        finish(found, error)
      }
      store.execute(query)
    }

    for metric in metrics {
      guard let type = sessionType(metric) else { continue }
      group.enter()
      let query = HKSampleQuery(
        sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end),
        limit: HKObjectQueryNoLimit, sortDescriptors: nil
      ) { _, samples, error in
        // Someone who connected Health before this type joined readTypes has
        // not been asked for it; taken to fail as not determined (unchecked on
        // a device), which costs this metric alone until the sheet is shown.
        if let error, isNotDetermined(error) {
          finish([], nil)
          return
        }
        let sessions = (samples ?? []).map { ($0.startDate, $0.endDate) }
        finish(HealthDays.sessionMinuteRows(sessions, metric: metric, start: start, end: end, calendar), error)
      }
      store.execute(query)
    }

    if metrics.contains(moodMetric), #available(iOS 18.0, *) {
      group.enter()
      let query = HKSampleQuery(
        sampleType: HKSampleType.stateOfMindType(), predicate: HKQuery.predicateForSamples(withStart: start, end: end),
        limit: HKObjectQueryNoLimit, sortDescriptors: nil
      ) { _, samples, error in
        // Not asked for yet, as the session types above.
        if let error, isNotDetermined(error) {
          finish([], nil)
          return
        }
        // Penchant's own samples are left out: its mood logs stay in the
        // journal, and read back from Health they would count twice.
        let app = HKSource.default().bundleIdentifier
        let logs = (samples ?? []).compactMap { $0 as? HKStateOfMind }.filter {
          !HealthDays.ownMood(
            source: $0.sourceRevision.source.bundleIdentifier, app: app,
            syncID: $0.metadata?[HKMetadataKeySyncIdentifier] as? String)
        }.map {
          (at: $0.startDate, daily: $0.kind == .dailyMood, valence: $0.valence)
        }
        finish(HealthDays.moodRows(logs, metric: moodMetric, start: start, end: end, calendar), error)
      }
      store.execute(query)
    }

    if metrics.contains(menstrualFlow) {
      group.enter()
      let query = HKSampleQuery(
        sampleType: HKCategoryType(.menstrualFlow), predicate: HKQuery.predicateForSamples(withStart: start, end: end),
        limit: HKObjectQueryNoLimit, sortDescriptors: nil
      ) { _, samples, error in
        // As for the session types: asked of someone who connected before it
        // joined readTypes, it costs this metric alone.
        if let error, isNotDetermined(error) {
          finish([], nil)
          return
        }
        let days = (samples ?? []).compactMap { $0 as? HKCategorySample }.map { (start: $0.startDate, value: $0.value) }
        finish(HealthDays.flowDayRows(days, metric: menstrualFlow, start: start, end: end, calendar), error)
      }
      store.execute(query)
    }

    let wantedSleep = HealthDays.sleepMetrics.filter { metrics.contains($0.id) }
    let wantedTiming = HealthDays.sleepTimingMetrics.intersection(metrics)
    let wantsSleepingHeartRate = metrics.contains(sleepingHeartRate)
    if !wantedSleep.isEmpty || !wantedTiming.isEmpty || wantsSleepingHeartRate {
      group.enter()
      let (from, to) = HealthDays.sleepFetchWindow(start: start, end: end, calendar)
      let query = HKSampleQuery(
        sampleType: HKCategoryType(.sleepAnalysis),
        predicate: HKQuery.predicateForSamples(withStart: from, end: to), limit: HKObjectQueryNoLimit,
        sortDescriptors: nil
      ) { _, samples, error in
        let sleep = sleepSamples(samples)
        let sleepRows =
          HealthDays.sleepRows(sleep, metrics: wantedSleep, start: start, end: end, calendar)
          + HealthDays.sleepTimingRows(sleep, metrics: wantedTiming, start: start, end: end, calendar)
        let asleep = HealthDays.asleepIntervals(HealthDays.nights(sleep, start: start, end: end, calendar))
        guard wantsSleepingHeartRate, error == nil, !asleep.isEmpty else {
          finish(sleepRows, error)
          return
        }
        nightHeartRate(asleep: asleep) { heartRows, heartError in
          // Someone who connected Health before heart rate joined readTypes
          // has not been asked for it. HealthKit is taken to fail that read as
          // not determined (unchecked on a device); it costs sleepingHeartRate
          // alone, not the sleep rows and every other metric with it.
          if (heartError as? HKError)?.code == .errorAuthorizationNotDetermined {
            finish(sleepRows, nil)
          } else {
            finish(sleepRows + heartRows, heartError)
          }
        }
      }
      store.execute(query)
    }

    group.notify(queue: .global(qos: .userInitiated)) {
      if let firstError {
        completion(.failure(firstError))
      } else {
        completion(.success(rows))
      }
    }
  }

  private static func sleepSamples(_ samples: [HKSample]?) -> [HealthDays.SleepSample] {
    ((samples as? [HKCategorySample]) ?? []).map { sample in
      let source = sample.sourceRevision.source.bundleIdentifier
      let product = sample.sourceRevision.productType
      return HealthDays.SleepSample(
        start: sample.startDate, end: sample.endDate, value: sample.value, source: source,
        watch: product?.hasPrefix("Watch") == true && source.hasPrefix("com.apple.health"))
    }
  }

  // The spans in bed or asleep that start in [from, to), as one page of
  // samples with value 0, each night from the source the sleep metrics use.
  // A year of nights is a few thousand samples, so there is no paging.
  private static func bedSpans(
    from: Int64, to: Int64, completion: @escaping (Result<[String: Any], Error>) -> Void
  ) {
    let first = calendar.startOfDay(for: HealthDays.date(micros: from))
    let last = HealthDays.adding(days: 2, to: calendar.startOfDay(for: HealthDays.date(micros: to)), calendar)
    let (fetchFrom, fetchTo) = HealthDays.sleepFetchWindow(start: first, end: last, calendar)
    let query = HKSampleQuery(
      sampleType: HKCategoryType(.sleepAnalysis),
      predicate: HKQuery.predicateForSamples(withStart: fetchFrom, end: fetchTo), limit: HKObjectQueryNoLimit,
      sortDescriptors: nil
    ) { _, samples, error in
      if let error, !isNoData(error) {
        completion(.failure(error))
        return
      }
      let nights = HealthDays.nights(sleepSamples(samples), start: first, end: last, calendar)
      let spans = HealthDays.bedSpans(nights).filter {
        let start = HealthDays.micros($0.0)
        return start >= from && start < to
      }
      let flat = HealthDays.flatten(spans.map { HealthDays.QuantitySample(start: $0.0, end: $0.1, value: 0) })
      let data = flat.withUnsafeBufferPointer { Data(buffer: $0) }
      completion(.success(["samples": FlutterStandardTypedData(float64: data), "next": NSNull()]))
    }
    store.execute(query)
  }

  // Reads only the heart rate inside each night's asleep span, so a year of
  // nights is not a year of heart rate.
  private static func nightHeartRate(
    asleep: [String: [(Date, Date)]], completion: @escaping ([[String: Any]], Error?) -> Void
  ) {
    let predicate = NSCompoundPredicate(
      orPredicateWithSubpredicates: HealthDays.spans(asleep).map {
        HKQuery.predicateForSamples(withStart: $0.0, end: $0.1)
      })
    let unit = HKUnit.count().unitDivided(by: .minute())
    let query = HKSampleQuery(
      sampleType: HKQuantityType(.heartRate), predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil
    ) { _, samples, error in
      let heart = ((samples as? [HKQuantitySample]) ?? []).map {
        HealthDays.QuantitySample(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: unit))
      }
      completion(HealthDays.meanInsideRows(heart, asleep: asleep, metric: sleepingHeartRate), error)
    }
    store.execute(query)
  }

  // One page: up to limit samples whose start is in [from, to), sorted by
  // start, as ["samples": [start, end, value, ...] in microseconds since 1970,
  // "next": the start to read the next page from, or null when this is the
  // last]. The bounds are on the start alone, unlike predicateForSamples's
  // overlap, so a long sample begun before from is not read twice.
  private static func samples(
    type: (type: HKQuantityType, unit: HKUnit), from: Int64, to: Int64, limit: Int,
    completion: @escaping (Result<[String: Any], Error>) -> Void
  ) {
    let bounds = HealthDays.queryBounds(from: from, to: to)
    let predicate = NSPredicate(
      format: "%K >= %@ AND %K < %@",
      HKPredicateKeyPathStartDate, bounds.lower as NSDate,
      HKPredicateKeyPathStartDate, bounds.upper as NSDate)
    let query = HKSampleQuery(
      sampleType: type.type, predicate: predicate, limit: limit,
      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
    ) { _, samples, error in
      if let error, !isNoData(error) {
        completion(.failure(error))
        return
      }
      let read = ((samples as? [HKQuantitySample]) ?? []).map {
        HealthDays.QuantitySample(start: $0.startDate, end: $0.endDate, value: $0.quantity.doubleValue(for: type.unit))
      }
      guard let page = HealthDays.page(read, from: from, to: to, limit: limit) else {
        completion(.failure(HKError(.errorInvalidArgument)))
        return
      }
      let flat = HealthDays.flatten(page.samples)
      let data = flat.withUnsafeBufferPointer { Data(buffer: $0) }
      completion(
        .success([
          "samples": FlutterStandardTypedData(float64: data),
          "next": page.next.map { NSNumber(value: $0) } ?? NSNull(),
        ]))
    }
    store.execute(query)
  }
}

// Anchored sync: which days of which metrics changed since Dart last read
// them, kept in Caches (not backed up, so no Health-derived state reaches
// iCloud) with each type's anchor. Observer queries with background delivery
// mark changes while the app is closed, so an open of Insights reads only
// those days. Work runs one job at a time on the queue, each loading and
// saving the state, so an observer's job and Dart's call never interleave.
extension HealthChannel {
  enum Sync {
    private static let queue = DispatchQueue(label: "com.screendead.penchant.health-sync", qos: .utility)
    // Touched on queue only.
    private static var observed: Set<String> = []
    private static let pageLimit = 10_000
    // A first anchor comes from the samples of this many recent days, so the
    // first sync does not read a type's whole history to find where it ends.
    private static let seedDays = 7.0

    private static var stateURL: URL? {
      FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
        .appendingPathComponent("health-sync.json")
    }

    private static func load() -> HealthDays.SyncState {
      guard let url = stateURL, let data = try? Data(contentsOf: url),
        let state = try? JSONDecoder().decode(HealthDays.SyncState.self, from: data)
      else { return HealthDays.SyncState() }
      return state
    }

    private static func save(_ state: HealthDays.SyncState) {
      guard let url = stateURL, let data = try? JSONEncoder().encode(state) else { return }
      try? data.write(to: url, options: .atomic)
    }

    private static func types(for metric: String) -> [HKSampleType] {
      if let s = HealthChannel.statistic(metric) { return [s.type] }
      if let type = HealthChannel.sessionType(metric) { return [type] }
      if metric == HealthChannel.menstrualFlow { return [HKCategoryType(.menstrualFlow)] }
      if metric == HealthChannel.moodMetric { return HealthChannel.stateOfMindType.map { [$0] } ?? [] }
      let sleep = HKCategoryType(.sleepAnalysis)
      if metric == HealthChannel.sleepingHeartRate { return [sleep, HKQuantityType(.heartRate)] }
      if HealthDays.sleepMetrics.contains(where: { $0.id == metric }) || HealthDays.sleepTimingMetrics.contains(metric) {
        return [sleep]
      }
      return []
    }

    private static func typesByID(_ metrics: [String]) -> [String: (type: HKSampleType, metrics: [String])] {
      var out: [String: (type: HKSampleType, metrics: [String])] = [:]
      for metric in metrics {
        for type in types(for: metric) {
          out[type.identifier, default: (type: type, metrics: [])].metrics.append(metric)
        }
      }
      return out
    }

    private static func anchored(
      _ type: HKSampleType, predicate: NSPredicate?, anchor: HKQueryAnchor?, limit: Int
    ) -> (samples: [HKSample], deleted: Int, anchor: HKQueryAnchor?, error: Error?) {
      let done = DispatchSemaphore(value: 0)
      var out: (samples: [HKSample], deleted: Int, anchor: HKQueryAnchor?, error: Error?) = ([], 0, nil, nil)
      let query = HKAnchoredObjectQuery(type: type, predicate: predicate, anchor: anchor, limit: limit) {
        _, samples, deleted, newAnchor, error in
        out = (samples ?? [], deleted?.count ?? 0, newAnchor, error)
        done.signal()
      }
      HealthChannel.store.execute(query)
      done.wait()
      return out
    }

    // Reads every change to type since its anchor into state, page by page,
    // each page's marks saved with its anchor. A deletion names no day, so it
    // marks the metrics whole. With no anchor yet the metrics are read whole
    // and the anchor comes from recent samples: changes after it are seen,
    // and an older one seen twice only rereads a day.
    private static func catchUp(_ type: HKSampleType, metrics: [String], _ state: inout HealthDays.SyncState)
      -> Error?
    {
      let id = type.identifier
      var anchor = state.anchors[id].flatMap {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0)
      }
      if anchor == nil {
        let since = Date().addingTimeInterval(-seedDays * 24 * 60 * 60)
        let seed = anchored(
          type, predicate: HKQuery.predicateForSamples(withStart: since, end: nil), anchor: nil,
          limit: HKObjectQueryNoLimit)
        if let error = seed.error, !tolerated(error) { return error }
        state.markWhole(metrics)
        if let next = seed.anchor,
          let data = try? NSKeyedArchiver.archivedData(withRootObject: next, requiringSecureCoding: true)
        {
          state.anchors[id] = data
        }
        return nil
      }
      while true {
        let page = anchored(type, predicate: nil, anchor: anchor, limit: pageLimit)
        if let error = page.error { return tolerated(error) ? nil : error }
        if page.deleted > 0 { state.markWhole(metrics) }
        var keys = Set<String>()
        for sample in page.samples {
          keys.formUnion(HealthDays.touchedKeys(start: sample.startDate, end: sample.endDate, HealthChannel.calendar))
        }
        if !keys.isEmpty { state.mark(metrics, keys: keys.sorted()) }
        if let next = page.anchor,
          let data = try? NSKeyedArchiver.archivedData(withRootObject: next, requiringSecureCoding: true)
        {
          state.anchors[id] = data
          anchor = next
        }
        save(state)
        if page.samples.count + page.deleted < pageLimit || page.anchor == nil { return nil }
      }
    }

    // A type never asked for (one added to readTypes since the sheet was last
    // shown) leaves its metrics whole with no anchor; its daily read answers
    // for it, so one such type does not fail every other's changes.
    private static func tolerated(_ error: Error) -> Bool {
      HealthChannel.isNoData(error) || HealthChannel.isNotDetermined(error)
    }

    // ["generation": Int, "days": [metric: [day key]], "whole": [metric]]:
    // what changed since the last handled generation, for the metrics asked.
    static func changes(metrics: [String], completion: @escaping (Result<[String: Any], Error>) -> Void) {
      queue.async {
        var state = load()
        let wanted = Array(Set(metrics)).sorted()
        state.metrics = wanted
        var failure: Error?
        for (_, entry) in typesByID(wanted).sorted(by: { $0.key < $1.key }) {
          if let error = catchUp(entry.type, metrics: entry.metrics, &state) {
            failure = error
            break
          }
        }
        save(state)
        observe(state)
        if let failure {
          completion(.failure(failure))
          return
        }
        let pending = state.pending(wanted)
        completion(.success(["generation": state.generation, "days": pending.days, "whole": pending.whole]))
      }
    }

    static func handled(generation: Int) {
      queue.async {
        var state = load()
        state.handled(through: generation)
        save(state)
      }
    }

    // After the Health sheet: a type just allowed holds history the anchor
    // has passed, so every metric is read whole again.
    static func reset() {
      queue.async {
        var state = load()
        state.anchors = [:]
        state.markWhole(state.metrics)
        save(state)
      }
    }

    // From application(_:didFinishLaunchingWithOptions:), as background
    // delivery requires; nothing until Dart has asked for changes once.
    static func start() {
      guard HKHealthStore.isHealthDataAvailable() else { return }
      queue.async { observe(load()) }
    }

    // Hourly at most: stepCount is capped there anyway, and a sleep or a
    // morning reading lands well before the page is next opened.
    private static func observe(_ state: HealthDays.SyncState) {
      for (id, entry) in typesByID(state.metrics) where !observed.contains(id) {
        observed.insert(id)
        let query = HKObserverQuery(sampleType: entry.type, predicate: nil) { _, done, error in
          guard error == nil else {
            done()
            return
          }
          queue.async {
            var state = load()
            let metrics = typesByID(state.metrics)[id]?.metrics ?? []
            if !metrics.isEmpty { _ = catchUp(entry.type, metrics: metrics, &state) }
            save(state)
            done()
          }
        }
        HealthChannel.store.execute(query)
        HealthChannel.store.enableBackgroundDelivery(for: entry.type, frequency: .hourly) { _, _ in }
      }
    }
  }
}
