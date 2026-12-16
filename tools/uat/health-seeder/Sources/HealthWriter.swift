import Foundation
import HealthKit

struct SeedError: Error, CustomStringConvertible {
  let description: String
  init(_ d: String) { description = d }
}

private let bpm = HKUnit.count().unitDivided(by: .minute())
private let ms = HKUnit.secondUnit(with: .milli)

final class HealthWriter {
  let store = HKHealthStore()
  var counts: [String: Int] = [:]
  var firstWorkoutCheck = ""
  private var pending: [HKObject] = []

  static let quantityIds: [HKQuantityTypeIdentifier] = [
    .stepCount, .heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .respiratoryRate,
    .activeEnergyBurned, .distanceWalkingRunning, .distanceCycling, .bodyMass,
  ]
  static let categoryIds: [HKCategoryTypeIdentifier] = [.sleepAnalysis, .mindfulSession]

  static var shareTypes: Set<HKSampleType> {
    var s = Set<HKSampleType>(quantityIds.map { HKQuantityType($0) })
    for id in categoryIds { s.insert(HKCategoryType(id)) }
    s.insert(HKObjectType.workoutType())
    return s
  }

  // Returns true when HealthKit is about to show its sheet.
  func needsSheet() async throws -> Bool {
    try await store.statusForAuthorizationRequest(toShare: Self.shareTypes, read: []) == .shouldRequest
  }

  func authorize() async throws {
    guard HKHealthStore.isHealthDataAvailable() else { throw SeedError("health data unavailable") }
    try await store.requestAuthorization(toShare: Self.shareTypes, read: [])
    let denied = Self.shareTypes.filter { store.authorizationStatus(for: $0) != .sharingAuthorized }
    if !denied.isEmpty {
      throw SeedError("health share not authorized: " + denied.map(\.identifier).sorted().joined(separator: ","))
    }
  }

  // Everything this app wrote before, so a re-run replaces rather than doubles.
  func wipe() async throws -> Int {
    let own = HKQuery.predicateForObjects(from: HKSource.default())
    var removed = 0
    for type in Self.shareTypes {
      removed += try await withCheckedThrowingContinuation { (c: CheckedContinuation<Int, Error>) in
        store.deleteObjects(of: type, predicate: own) { _, n, error in
          if let error, (error as? HKError)?.code != .errorNoData { c.resume(throwing: error) } else { c.resume(returning: n) }
        }
      }
    }
    return removed
  }

  private func add(_ obj: HKObject, _ key: String) async throws {
    pending.append(obj)
    counts[key, default: 0] += 1
    if pending.count >= 2000 { try await flush() }
  }

  func flush() async throws {
    guard !pending.isEmpty else { return }
    try await store.save(pending)
    pending.removeAll()
  }

  private func quantity(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ v: Double, _ s: Date, _ e: Date) -> HKQuantitySample {
    HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: v), start: s, end: e)
  }

  // Sleep intervals written so far and coming next, for the self-check below.
  private var nights: [(Date, Date)] = []

  private func q(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ v: Double, _ s: Date, _ e: Date, _ key: String, now: Date) async throws {
    guard e <= now, v > 0 else { return }
    // Awake-only samples must never fall inside a night.
    if key == "steps" || key == "dayHeartRate" || key.hasPrefix("workout"),
       nights.contains(where: { $0.0 < max(e, s.addingTimeInterval(1)) && s < $0.1 }) {
      counts["overlapsNight", default: 0] += 1
    }
    try await add(quantity(id, unit, v, s, e), key)
  }

  func seed(_ p: Persona, now: Date, log: @MainActor (String) -> Void) async throws {
    // One extra older day: its plan says whether the first night is a bad one.
    let plans = dayPlans(p, from: p.days, to: 0, now: now)
    for i in 1..<plans.count where !plans[i].inGap {
      try await seedDay(p, plans[i], prev: plans[i - 1], now: now)
      if i % 30 == 0 { await log("health: \(i)/\(plans.count - 1) days") }
    }
    try await flush()
  }

  private func at(_ midnight: Date, _ hour: Double) -> Date { midnight.addingTimeInterval(hour * 3600) }

  private func seedDay(_ p: Persona, _ plan: DayPlan, prev prevPlan: DayPlan, now: Date) async throws {
    var r = Rng("\(p.id)/health/\(plan.daysAgo)")
    let m = plan.midnight
    let weekend = plan.weekday == 1 || plan.weekday == 7

    // The night that started yesterday evening ends this morning; the next
    // starts tonight. Everything awake (steps, daytime heart rate, workouts)
    // stays between them.
    let night = sleep(p, plan, bad: prevPlan.bad)
    let tonight = sleep(p, DayPlan(daysAgo: plan.daysAgo - 1, midnight: Calendar.current.date(byAdding: .day, value: 1, to: m)!,
                                   weekday: 0, bad: false, travel: false, inGap: false, workouts: []), bad: plan.bad)
    let wake = night.end
    nights = [(night.start, night.end), (tonight.start, tonight.end)]
    let awakeFrom = wake.addingTimeInterval(600)
    let awakeTo = tonight.start.addingTimeInterval(-600)
    let awakeHours = max(0, awakeTo.timeIntervalSince(awakeFrom) / 3600)
    func awakeAt(_ fraction: Double) -> Date { awakeFrom.addingTimeInterval(fraction * awakeHours * 3600) }

    // Workouts first: the cumulative types below leave their intervals to them.
    var spans: [(Date, Date)] = []
    var workoutSteps = 0.0
    for w in plan.workouts {
      var s = at(m, w.startHour)
      if s < wake.addingTimeInterval(1800) { s = wake.addingTimeInterval(1800 + r.range(0, 1200)) }
      let e = s.addingTimeInterval(w.minutes * 60)
      guard e <= now, e <= awakeTo, !spans.contains(where: { $0.0 < e && s < $0.1 }) else { continue }
      spans.append((s, e))
      if nights.contains(where: { $0.0 < e && s < $0.1 }) { counts["overlapsNight", default: 0] += 1 }
      workoutSteps += try await workout(p, w, s, e, &r)
    }

    // Steps, distance and active energy by hour, clipped around workouts.
    // 06:00-01:00, renormalised over the part of each hour spent awake.
    let weights: [Double] = [0.2, 0.3, 1.6, 1.0, 0.6, 0.7, 1.4, 1.2, 0.6, 0.6, 0.8, 1.5, 1.3, 0.9, 0.7, 0.5, 0.3, 0.2, 0.1]
    func slot(_ i: Int) -> [(Date, Date)] {
      let a = max(at(m, Double(6 + i)), awakeFrom), b = min(at(m, Double(7 + i)), awakeTo)
      return b.timeIntervalSince(a) >= 60 ? [(a, b)] : []
    }
    func awakeShare(_ i: Int) -> Double { slot(i).reduce(0) { $0 + $1.1.timeIntervalSince($1.0) / 3600 } }
    var target = max(800, r.normal(p.steps * (weekend ? 0.85 : 1) * (plan.travel ? 1.25 : 1), p.stepsSD))
    target = max(target * 0.4, target - workoutSteps)
    let wsum = weights.indices.reduce(0) { $0 + weights[$1] * awakeShare($1) }
    for (i, w) in weights.enumerated() {
      let hourSteps = target * w / max(wsum, 0.1) * r.range(0.6, 1.4)
      for (slotStart, slotEnd) in slot(i) {
      for (s, e) in clip(slotStart, slotEnd, spans) {
        let frac = e.timeIntervalSince(s) / 3600
        let steps = (hourSteps * frac).rounded()
        try await q(.stepCount, .count(), steps, s, e, "steps", now: now)
        try await q(.distanceWalkingRunning, .meter(), (steps * r.range(0.68, 0.78)).rounded(), s, e, "distanceWalkingRunning", now: now)
        try await q(.activeEnergyBurned, .kilocalorie(), ((steps * 0.04 + 6 * frac) * 10).rounded() / 10, s, e, "activeEnergy", now: now)
      }
      }
    }

    if night.end <= now {
      for seg in night.segments {
        try await add(HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: seg.value.rawValue, start: seg.start, end: seg.end), "sleep")
      }
      try await add(HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: HKCategoryValueSleepAnalysis.inBed.rawValue, start: night.start, end: night.end), "sleepInBed")
      let badNight = night.bad
      let asleep = night.segments.filter { $0.value != .awake }
      // Heart rate about every 40 minutes asleep, HRV and breathing a few times a night.
      var t = night.start.addingTimeInterval(r.range(600, 1800))
      while t < night.end {
        if asleep.contains(where: { $0.start <= t && t < $0.end }) {
          try await q(.heartRate, bpm, (r.normal(p.restingHR - 5 + (badNight ? 4 : 0), 2)).rounded(), t, t, "heartRate", now: now)
        }
        t = t.addingTimeInterval(r.range(1800, 3000))
      }
      for k in 0..<3 {
        let seg = asleep[min(asleep.count - 1, (asleep.count * (2 * k + 1)) / 6)]
        let ts = seg.start.addingTimeInterval(seg.end.timeIntervalSince(seg.start) / 2)
        let base = p.hrv * (badNight ? r.range(0.5, 0.65) : 1)
        try await q(.heartRateVariabilitySDNN, ms, (base * exp(r.normal(0, 0.12)) * 10).rounded() / 10, ts, ts, "hrv", now: now)
      }
      for k in 0..<4 {
        let seg = asleep[min(asleep.count - 1, (asleep.count * (2 * k + 1)) / 8)]
        let ts = seg.start.addingTimeInterval(seg.end.timeIntervalSince(seg.start) / 3)
        try await q(.respiratoryRate, bpm, (r.normal(14.6 + (badNight ? 1.0 : 0), 0.6) * 10).rounded() / 10, ts, ts, "respiratoryRate", now: now)
      }
    }

    // Resting heart rate, worse after a bad day or night.
    let yesterdayBad = night.bad
    let rhr = p.restingHR + (yesterdayBad ? r.range(5, 9) : 0) + r.normal(0, 1.5)
    let rhrAt = wake.addingTimeInterval(3600)
    try await q(.restingHeartRate, bpm, rhr.rounded(), rhrAt, rhrAt, "restingHeartRate", now: now)

    // Daytime heart rate, outside workouts.
    for _ in 0..<8 {
      let t = awakeAt(r.range(0.05, 0.97))
      if spans.contains(where: { $0.0 <= t && t < $0.1 }) { continue }
      try await q(.heartRate, bpm, max(rhr + 5, r.normal(rhr + 18, 8)).rounded(), t, t, "dayHeartRate", now: now)
    }

    if let bm = p.bodyMass, plan.daysAgo % bm.everyDays == 0 {
      let dayIndex = Double(p.days - 1 - plan.daysAgo)
      let kg = bm.start + bm.perDay * dayIndex + r.normal(0, 0.25)
      let t = wake.addingTimeInterval(r.range(900, 2400))
      try await q(.bodyMass, .gramUnit(with: .kilo), (kg * 10).rounded() / 10, t, t, "bodyMass", now: now)
    }

    if r.chance(p.mindfulRate) {
      let s = r.chance(0.5) ? wake.addingTimeInterval(r.range(600, 1800)) : awakeTo.addingTimeInterval(-r.range(1800, 3600))
      let e = s.addingTimeInterval(r.range(8, 20).rounded() * 60)
      if e <= now {
        try await add(HKCategorySample(type: HKCategoryType(.mindfulSession), value: HKCategoryValue.notApplicable.rawValue, start: s, end: e), "mindful")
      }
    }
  }

  private func clip(_ a: Date, _ b: Date, _ spans: [(Date, Date)]) -> [(Date, Date)] {
    var pieces = [(a, b)]
    for (s, e) in spans {
      pieces = pieces.flatMap { (x, y) -> [(Date, Date)] in
        if e <= x || s >= y { return [(x, y)] }
        var out: [(Date, Date)] = []
        if s > x { out.append((x, s)) }
        if e < y { out.append((e, y)) }
        return out
      }
    }
    return pieces.filter { $0.1.timeIntervalSince($0.0) >= 60 }
  }

  // Returns the steps taken in it.
  private func workout(_ p: Persona, _ w: WorkoutSpec, _ s: Date, _ e: Date, _ r: inout Rng) async throws -> Double {
    let config = HKWorkoutConfiguration()
    let kcalPerMin: Double
    let hr: (Double, Double)
    let stepsPerKm: Double
    var distanceId: HKQuantityTypeIdentifier? = .distanceWalkingRunning
    switch w.kind {
    case .walk:
      config.activityType = .walking; config.locationType = .outdoor
      kcalPerMin = 4.2; hr = (98, 116); stepsPerKm = 1320
    case .run:
      config.activityType = .running; config.locationType = .outdoor
      kcalPerMin = 11; hr = (142, 166); stepsPerKm = 1080
    case .strength:
      config.activityType = .traditionalStrengthTraining; config.locationType = .indoor
      kcalPerMin = 6; hr = (108, 132); stepsPerKm = 0; distanceId = nil
    case .yoga:
      config.activityType = .yoga; config.locationType = .indoor
      kcalPerMin = 3.5; hr = (82, 104); stepsPerKm = 0; distanceId = nil
    case .cycle:
      config.activityType = .cycling; config.locationType = .outdoor
      kcalPerMin = 8.5; hr = (122, 148); stepsPerKm = 0; distanceId = .distanceCycling
    }
    let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: nil)
    try await builder.beginCollection(at: s)
    var samples: [HKSample] = []
    let chunk: TimeInterval = 300
    let total = e.timeIntervalSince(s)
    var steps = 0.0
    var t = s
    while t < e {
      let u = min(e, t.addingTimeInterval(chunk))
      let frac = u.timeIntervalSince(t) / total
      let km = w.km * frac * r.range(0.9, 1.1)
      samples.append(quantity(.activeEnergyBurned, .kilocalorie(), (kcalPerMin * u.timeIntervalSince(t) / 60 * r.range(0.85, 1.15) * 10).rounded() / 10, t, u))
      if let distanceId, km > 0 { samples.append(quantity(distanceId, .meter(), (km * 1000).rounded(), t, u)) }
      if stepsPerKm > 0 {
        let n = (km * stepsPerKm).rounded()
        steps += n
        samples.append(quantity(.stepCount, .count(), n, t, u))
      }
      t = u
    }
    var h = s.addingTimeInterval(60)
    while h < e {
      samples.append(quantity(.heartRate, bpm, r.range(hr.0, hr.1).rounded(), h, h))
      h = h.addingTimeInterval(180)
    }
    try await builder.addSamples(samples)
    try await builder.addMetadata([HKMetadataKeyIndoorWorkout: config.locationType == .indoor])
    try await builder.endCollection(at: e)
    guard let saved = try await builder.finishWorkout() else { throw SeedError("workout not saved") }
    for x in samples { counts[(x.sampleType as? HKQuantityType).map { "workout." + shortName($0) } ?? "workout.other", default: 0] += 1 }
    counts["workouts", default: 0] += 1
    counts["workout.\(w.kind.rawValue)", default: 0] += 1
    if counts["workouts"] == 1 {
      let avg = saved.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: bpm)
      let dist = distanceId.flatMap { saved.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: .meter()) }
      firstWorkoutCheck = ("first workout statistics: \(w.kind.rawValue) avgHR=\(avg.map { String(Int($0)) } ?? "nil") distance_m=\(dist.map { String(Int($0)) } ?? "nil")")
    }
    return steps
  }

  private func shortName(_ t: HKQuantityType) -> String {
    switch t.identifier {
    case HKQuantityTypeIdentifier.activeEnergyBurned.rawValue: return "activeEnergy"
    case HKQuantityTypeIdentifier.heartRate.rawValue: return "heartRate"
    case HKQuantityTypeIdentifier.stepCount.rawValue: return "steps"
    case HKQuantityTypeIdentifier.distanceCycling.rawValue: return "distanceCycling"
    default: return "distanceWalkingRunning"
    }
  }

  struct Segment { let start: Date; let end: Date; let value: HKCategoryValueSleepAnalysis }
  struct Night { let start: Date; let end: Date; let segments: [Segment]; let bad: Bool }

  // The night that started the evening before plan's day, staged in ~90 minute
  // cycles: deep early, REM late, brief wakes between cycles, longer ones on a
  // bad night.
  private func sleep(_ p: Persona, _ plan: DayPlan, bad: Bool) -> Night {
    let prev = Calendar.current.date(byAdding: .day, value: -1, to: plan.midnight)!
    let prevWeekday = Calendar.current.component(.weekday, from: prev)
    var n = Rng("\(p.id)/night/\(plan.daysAgo)")
    let weekendNight = prevWeekday == 6 || prevWeekday == 7
    let broken = bad && p.badNights
    let bedHour = n.normal(p.bedtime + (weekendNight ? 0.5 : 0) + (bad && p.id == "sam" ? 0.6 : 0), p.bedtimeSD)
    var target: Double
    if p.id == "sam" {
      target = bad ? n.range(5.4, 5.9) : n.range(5.8, 6.5)
    } else {
      target = max(4.0, n.normal(p.sleepHours - (broken ? 0.4 : 0), p.sleepSD))
    }
    target *= 3600
    let start = prev.addingTimeInterval(bedHour * 3600)
    var segs: [Segment] = []
    var t = start
    func put(_ v: HKCategoryValueSleepAnalysis, _ minutes: Double) {
      let e = t.addingTimeInterval(max(1, minutes) * 60)
      segs.append(Segment(start: t, end: e, value: v))
      t = e
    }
    put(.awake, n.range(4, broken ? 30 : 15))
    var asleep = 0.0
    var cycle = 0
    while asleep < target {
      let deep = cycle < 2 ? n.range(22, 40) : (cycle < 3 ? n.range(8, 18) : n.range(0, 5))
      let rem = min(45, 10 + 7 * Double(cycle) + n.range(-4, 6))
      let core = max(30, 92 - deep - rem + n.range(-8, 8))
      for (v, mins) in [(HKCategoryValueSleepAnalysis.asleepCore, core / 2), (.asleepDeep, deep), (.asleepCore, core / 2), (.asleepREM, rem)] {
        guard mins >= 1, asleep < target else { continue }
        let m = min(mins, (target - asleep) / 60)
        put(v, m)
        asleep += m * 60
      }
      if asleep < target {
        if broken && n.chance(0.5) { put(.awake, n.range(10, 35)) } else if n.chance(0.35) { put(.awake, n.range(1, 5)) }
      }
      cycle += 1
    }
    put(.awake, n.range(2, 8))
    return Night(start: start, end: t, segments: segs, bad: bad)
  }
}
