import Foundation
import Store

// Readiness (docs/fitness/evidence.md §5.2): the night's recovery signals can only ever make a day easier. Port of
// the frozen app's `lib/train/readiness.dart`; fixtures/known-answers/16 pins it. The rule is judgement built on
// Kiviniemi 2007's thresholds, applied to the Watch's passive SDNN; the resting-heart-rate +5 bpm floor is
// unsourced.

public struct RecoveryInputs: Sendable {
    /// SDNN samples, any number a day.
    public var hrv: [(day: DayKey, sdnnMs: Double)]
    public var restingHr: [(day: DayKey, bpm: Double)]
    public var sleepHoursLastNight: Double?
    /// Grams of alcohol logged from 12:00 the previous day to bedtime.
    public var alcoholGramsLastEvening: Double?
    public var bodyKg: Double?

    public init(
        hrv: [(day: DayKey, sdnnMs: Double)] = [], restingHr: [(day: DayKey, bpm: Double)] = [],
        sleepHoursLastNight: Double? = nil, alcoholGramsLastEvening: Double? = nil, bodyKg: Double? = nil
    ) {
        self.hrv = hrv
        self.restingHr = restingHr
        self.sleepHoursLastNight = sleepHoursLastNight
        self.alcoholGramsLastEvening = alcoholGramsLastEvening
        self.bodyKg = bodyKg
    }
}

/// Marks a session key that readiness changed (`n-w09-int~easy`), so the logs show which days were downgraded.
public let readinessKeyMark = "~"

/// Valid days the heart-rate terms need before they apply (§5.2).
private let baselineDays = 10

/// The alcohol bands need a body weight; without one, a default of 65 kg (judgement).
private let fallbackKg = 65.0

public func readinessFrom(_ inputs: RecoveryInputs, today day: DayKey) -> Readiness {
    var reasons: [String] = []

    let hrv = dailyMeans(inputs.hrv.map { ($0.day, $0.sdnnMs) }).mapValues { Foundation.log($0) }
    var hrvLow = false
    if let lnToday = hrv[day] {
        let base = before(hrv, day)
        if base.count >= baselineDays {
            let b = meanSd(base)
            var fellTwice = false
            if let y1 = hrv[day.adding(days: -1)], let y2 = hrv[day.adding(days: -2)] {
                fellTwice = lnToday < y1 && y1 < y2
            }
            hrvLow = lnToday < b.mean - b.sd || fellTwice
        }
    }
    if hrvLow {
        reasons.append("Your heart rate variability is below your usual range, a sign you haven't fully recovered.")
    }

    let rhr = dailyMeans(inputs.restingHr.map { ($0.day, $0.bpm) })
    var rhrHigh = false
    if let today = rhr[day] {
        let base = before(rhr, day)
        if base.count >= baselineDays {
            let b = meanSd(base)
            rhrHigh = today > b.mean + b.sd && today - b.mean >= 5
        }
    }
    if rhrHigh { reasons.append("Your heart was working harder overnight than usual.") }

    let sleepLow = inputs.sleepHoursLastNight.map { $0 >= 0 && $0 < 6 } ?? false
    if sleepLow { reasons.append("You slept less than six hours.") }

    let kg = inputs.bodyKg.flatMap { $0 > 0 ? $0 : nil } ?? fallbackKg
    let grams = inputs.alcoholGramsLastEvening ?? 0
    let alcHigh = grams > 0.75 * kg
    let alcMod = grams > 0.25 * kg
    if alcMod {
        reasons.append(
            alcHigh
                ? "You drank a fair amount last evening, and alcohol disturbs recovery overnight."
                : "You drank last evening, and alcohol disturbs recovery overnight.")
    }

    let flags = [hrvLow, rhrHigh, sleepLow, alcMod].filter { $0 }.count
    if alcHigh || flags >= 2 { return Readiness(.rest, reasons) }
    if flags == 1 { return Readiness(.easy, reasons) }
    return Readiness(.go)
}

/// The session as readiness leaves it (§5.2). Never harder: intervals become steady work (the same length on an
/// easy day, 20 minutes on a rest day), strength on a rest day loses a set and stops 2 reps further from failure,
/// and everything else stays as planned. A changed plan's key carries `readinessKeyMark`.
public func applyReadiness(_ planned: SessionPlan, _ readiness: Readiness) -> SessionPlan {
    if readiness.level == .go { return planned }
    let rest = readiness.level == .rest
    let mark = readinessKeyMark + (rest ? "rest" : "easy")
    switch planned.kind {
    case .intervals:
        return steady(
            key: planned.key + mark, minutes: rest ? min(20, planned.minutes) : planned.minutes,
            why: rest
                ? "Your body hasn't recovered overnight, so today's hard spells become 20 steady minutes. Rest "
                    + "instead if you would rather."
                : "Your body hasn't fully recovered overnight, so today's hard spells become steady work of the "
                    + "same length.",
            hrStop: planned.hrStop)
    case .strength:
        if !rest { return planned }
        let groups = planned.groups.map { BlockGroup(blocks: $0.blocks.map(lighter), iterations: $0.iterations) }
        var all = planned.warmup
        for g in groups { for _ in 0..<g.iterations { all += g.blocks } }
        all += planned.cooldown
        var out = planned
        out.key = planned.key + mark
        out.minutes = min(planned.minutes, strengthMinutes(all))
        out.groups = groups
        out.why =
            "Your body hasn't recovered overnight, so today is lighter: one set fewer of each move, and stop each "
            + "set with 2 more reps in you."
        return out
    case .walk, .easy, .snack:
        return planned
    }
}

private func lighter(_ b: Block) -> Block {
    guard let sets = b.sets else { return b }
    let fewer = sets > 1 ? sets - 1 : 1
    var out = b
    if let at = b.name.range(of: " \(sets)×", options: .backwards) {
        out.name = strengthBlockName(String(b.name[..<at.lowerBound]), fewer, String(b.name[at.upperBound...]))
    }
    out.sets = fewer
    if b.target.type == .rir { out.target = Target(.rir, b.target.low + 2, b.target.high + 2) }
    return out
}

private func steady(key: String, minutes: Int, why: String, hrStop: Int?) -> SessionPlan {
    SessionPlan(
        key: key, kind: .easy, title: "Steady cardio", minutes: minutes,
        warmup: [
            Block(
                name: "Warm-up", seconds: 300, target: Target(.hrPctMax, 0.5, 0.6),
                cue: "No heart rate? Go by feel: very light to light.")
        ],
        groups: [
            BlockGroup(blocks: [
                Block(
                    name: "Steady pace", seconds: (minutes - 10) * 60, target: Target(.hrPctMax, 0.6, 0.7),
                    cue: "You can still talk in full sentences. No heart rate? Go by feel: light to somewhat hard.")
            ])
        ],
        cooldown: [
            Block(
                name: "Cool-down", seconds: 300, target: Target(.hrPctMax, 0.5, 0.6),
                cue: "No heart rate? Go by feel: extremely light to very light.")
        ],
        why: why, hrStop: hrStop)
}

/// The mean of each day's valid (positive, finite) samples, summed in the order given.
private func dailyMeans(_ samples: [(DayKey, Double)]) -> [DayKey: Double] {
    var byDay: [DayKey: [Double]] = [:]
    for (day, v) in samples where v.isFinite && v > 0 { byDay[day, default: []].append(v) }
    return byDay.mapValues { $0.reduce(0, +) / Double($0.count) }
}

/// The values of the `baselineDays` most recent days before `day`, newest first.
private func before(_ byDay: [DayKey: Double], _ day: DayKey) -> [Double] {
    byDay.keys.filter { $0 < day }.sorted(by: >).prefix(baselineDays).map { byDay[$0]! }
}

private func meanSd(_ values: [Double]) -> (mean: Double, sd: Double) {
    let mean = values.dropFirst().reduce(values[0], +) / Double(values.count)
    let sumSq = values.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) }
    return (mean, (sumSq / Double(values.count - 1)).squareRoot())
}
