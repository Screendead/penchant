import Engine
import Foundation
import Store

// A made-up person whose truth is known (docs/design/mood/stage-3.md section 11; ported from the Dart
// test/insights/truth/truth_person.dart). Each node's hidden value is in its own standard deviations, carried over
// from the day before, with a weekend shift, spells for two habits and, when asked, a hidden driver. A planted link
// adds `strength` times the source's standardised window to the target's day-to-day change. An engine sees only the
// rendered streams, as InsightsInput; the harness alone sees the truth.

public enum TruthNode {
    public static let valence = "mood.valence"
    public static let energy = "mood.energy"
    public static let sleep = "sleep.amount"
    public static let recovery = "recovery"
    public static let movement = "movement"
    public static let training = "training"
    public static let eating = "eating.energy"
    public static let caffeine = "caffeine"
    public static let alcohol = "alcohol"
    public static let weight = "weight"
    /// An input only, never a target.
    public static let urge = "urge"
    public static let wine = "habit:wine"
    public static let coffee = "habit:coffee"
    public static let snack = "habit:snack"

    public static func habit(_ id: String) -> String { "habit:\(id)" }
    public static func isHabit(_ node: String) -> Bool { node.hasPrefix("habit:") }

    public static let all = [sleep, recovery, weight, coffee, caffeine, valence, energy, snack, movement, training, eating, urge, wine, alcohol]

    /// Where in the wake-day each node's value sits: last night (0), the morning (1), the day (2), the evening (3).
    public static func phase(_ node: String) -> Int {
        switch node {
        case sleep, recovery: 0
        case weight, coffee, caffeine: 1
        case wine, alcohol: 3
        default: 2
        }
    }
}

public enum TruthLag: Int, Sendable, CaseIterable { case sameDay, previousDay, threeDays, week }

public struct PlantedLink: Hashable, Sendable, CustomStringConvertible {
    public let source: String
    public let target: String
    public let lag: TruthLag
    public let strength: Double
    public let sign: Int

    public init(_ source: String, _ target: String, _ lag: TruthLag, _ strength: Double, sign: Int = 1) {
        self.source = source
        self.target = target
        self.lag = lag
        self.strength = strength
        self.sign = sign
    }

    public var description: String { "\(source) -> \(target) (\(lag), \(sign < 0 ? "-" : "+")\(strength))" }
}

public enum TruthLinks {
    public static let ci: [PlantedLink] = [
        PlantedLink(TruthNode.wine, TruthNode.valence, .previousDay, 0.80, sign: -1),
        PlantedLink(TruthNode.urge, TruthNode.snack, .previousDay, 0.40),
        PlantedLink(TruthNode.wine, TruthNode.eating, .previousDay, 0.25),
        PlantedLink(TruthNode.coffee, TruthNode.valence, .sameDay, 0.15),
        PlantedLink(TruthNode.sleep, TruthNode.energy, .sameDay, 0.40),
    ]

    /// Twelve, four of each strength, over the fourteen grouped nodes.
    public static let wide: [PlantedLink] = [
        PlantedLink(TruthNode.wine, TruthNode.valence, .previousDay, 0.40, sign: -1),
        PlantedLink(TruthNode.sleep, TruthNode.energy, .sameDay, 0.40),
        PlantedLink(TruthNode.urge, TruthNode.snack, .previousDay, 0.40),
        PlantedLink(TruthNode.training, TruthNode.recovery, .previousDay, 0.40, sign: -1),
        PlantedLink(TruthNode.wine, TruthNode.eating, .previousDay, 0.25),
        PlantedLink(TruthNode.coffee, TruthNode.energy, .sameDay, 0.25),
        PlantedLink(TruthNode.movement, TruthNode.valence, .previousDay, 0.25),
        PlantedLink(TruthNode.alcohol, TruthNode.recovery, .previousDay, 0.25, sign: -1),
        PlantedLink(TruthNode.wine, TruthNode.weight, .previousDay, 0.15),
        PlantedLink(TruthNode.caffeine, TruthNode.snack, .sameDay, 0.15),
        PlantedLink(TruthNode.movement, TruthNode.eating, .previousDay, 0.15),
        PlantedLink(TruthNode.coffee, TruthNode.valence, .sameDay, 0.15),
    ]

    /// Twelve links drawn from `seed`, four of each strength, on pairs and lags the wide set does not fix: no node
    /// both a target and a source, the urge never a target, a same-day link only from an earlier phase.
    public static func random(seed: UInt64, slow: Bool = false) -> [PlantedLink] {
        var r = TruthRandom(seed: seed, salt: 0x51ED)
        var links: [PlantedLink] = []
        var sources: Set<String> = [], targets: Set<String> = []
        var incoming: [String: Double] = [:]
        let strengths = [0.40, 0.40, 0.40, 0.40, 0.25, 0.25, 0.25, 0.25, 0.15, 0.15, 0.15, 0.15]
        var tries = 0
        while links.count < strengths.count, tries < 10_000 {
            tries += 1
            let s = TruthNode.all[r.nextInt(TruthNode.all.count)], t = TruthNode.all[r.nextInt(TruthNode.all.count)]
            let strength = strengths[links.count]
            guard s != t, t != TruthNode.urge, !targets.contains(s), !sources.contains(t) else { continue }
            guard !links.contains(where: { $0.source == s && $0.target == t }) else { continue }
            guard (incoming[t] ?? 0) + strength * strength < 0.5 else { continue }
            // The same substance logged twice is one thing, never a pair.
            let same: Set<Set<String>> = [[TruthNode.wine, TruthNode.alcohol], [TruthNode.coffee, TruthNode.caffeine]]
            guard !same.contains([s, t]) else { continue }
            let canSame = TruthNode.phase(s) < TruthNode.phase(t)
            // With `slow`, two links in five act over three days or a week.
            let pick = r.nextDouble()
            let lag: TruthLag = slow && pick < 0.2 ? .threeDays : slow && pick < 0.4 ? .week : canSame && r.nextBool() ? .sameDay : .previousDay
            links.append(PlantedLink(s, t, lag, strength, sign: r.nextBool() ? 1 : -1))
            sources.insert(s)
            targets.insert(t)
            incoming[t, default: 0] += strength * strength
        }
        return links
    }
}

public let defaultDriven: [String: Int] = [
    TruthNode.valence: -1, TruthNode.sleep: -1, TruthNode.wine: 1, TruthNode.eating: 1, TruthNode.urge: 1,
]

public let defaultCarry: [String: Double] = [
    TruthNode.valence: 0.6, TruthNode.energy: 0.6, TruthNode.sleep: 0.3, TruthNode.recovery: 0.6, TruthNode.movement: 0.4,
    TruthNode.training: 0.3, TruthNode.eating: 0.3, TruthNode.caffeine: 0.4, TruthNode.alcohol: 0.4, TruthNode.weight: 0.97,
    TruthNode.urge: 0.6, TruthNode.wine: 0.3, TruthNode.coffee: 0.3, TruthNode.snack: 0.3,
]

private let weekendShift: [String: Double] = [
    TruthNode.wine: 0.8, TruthNode.alcohol: 0.8, TruthNode.valence: 0.5, TruthNode.snack: 0.3, TruthNode.sleep: 0.4,
    TruthNode.movement: -0.4, TruthNode.urge: 0.5, TruthNode.eating: 0.3,
]

private let spelled: Set<String> = [TruthNode.wine, TruthNode.snack]
private let spellShift = 0.5

public struct TruthSpec: Sendable {
    public var days = 180
    public var links: [PlantedLink] = []
    public var hiddenDriver = false
    public var driverLoading = 0.4
    public var driven = defaultDriven
    public var carry = defaultCarry
    public var checkInsPerDay = 3
    public var answered = 0.6
    public var missWhenLow = 0.0
    public var hasHealth = true
    public var healthMissing = 0.15
    public var mealsMissing = 0.15
    public var scaleMissing = 0.3
    public var quietDays = 0.05
    /// The weekdays that carry the weekend shift, 0 for Monday; the Dart generator's are Friday and Saturday.
    public var weekend: Set<Int> = [4, 5]
    /// Days of spell on average; the Dart generator's is 14.
    public var spellDays = 14.0

    public init(days: Int = 180, links: [PlantedLink] = [], hiddenDriver: Bool = false) {
        self.days = days
        self.links = links
        self.hiddenDriver = hiddenDriver
    }

    public var drivenPairs: Set<String> {
        guard hiddenDriver else { return [] }
        let nodes = driven.keys.sorted()
        var out: Set<String> = []
        for i in 0..<nodes.count { for j in (i + 1)..<nodes.count { out.insert("\(nodes[i])~\(nodes[j])") } }
        return out
    }
}

public struct TruthPerson: Sendable {
    public let input: InsightsInput
    public let planted: [PlantedLink]
    public let drivenPairs: Set<String>
    public let days: Int
}

public let truthZone = DayModel(timeZone: TimeZone(identifier: "UTC")!)
public let truthStart = DayKey(year: 2026, month: 1, day: 5)!
private let epoch = DayKey(year: 1970, month: 1, day: 1)!

func truthTime(_ day: DayKey, _ minutes: Int) -> Date {
    Date(timeIntervalSince1970: Double(epoch.days(to: day)) * 86_400 + Double(minutes) * 60)
}

private let burnIn = 30

func logistic(_ x: Double) -> Double { 1 / (1 + exp(-x)) }
func clampUnit(_ v: Double) -> Double { min(1, max(-1, v)) }

/// A person drawn from `seed` as `spec` says. `salt` separates scenarios and spans so the seed alone names the person.
public func truthPerson(seed: UInt64, salt: UInt64 = 0, _ spec: TruthSpec) -> TruthPerson {
    var incoming: [String: Double] = [:]
    for l in spec.links {
        precondition(l.target != TruthNode.urge, "urges are inputs only")
        precondition(l.lag != .sameDay || TruthNode.phase(l.source) < TruthNode.phase(l.target), "a same-day link runs from an earlier phase")
        incoming[l.target, default: 0] += l.strength * l.strength
    }
    precondition(incoming.values.allSatisfy { $0 < 1 }, "too much planted")

    var r = TruthRandom(seed: seed, salt: salt)
    let order = TruthNode.all.enumerated().sorted {
        (TruthNode.phase($0.element), $0.offset) < (TruthNode.phase($1.element), $1.offset)
    }.map(\.element)
    let total = spec.days + burnIn

    func sdOf(_ node: String) -> Double {
        let w = weekendShift[node] ?? 0
        let driver = spec.hiddenDriver && spec.driven[node] != nil ? spec.driverLoading * spec.driverLoading : 0
        let spell = spelled.contains(node) ? spellShift * spellShift : 0
        return (1 + w * w * (2.0 / 7) * (5.0 / 7) + driver + spell).squareRoot()
    }
    let sd = Dictionary(uniqueKeysWithValues: TruthNode.all.map { ($0, sdOf($0)) })
    var x = Dictionary(uniqueKeysWithValues: TruthNode.all.map { ($0, [Double](repeating: 0, count: total)) })
    var core = Dictionary(uniqueKeysWithValues: TruthNode.all.map { ($0, 0.0) })
    var spellOn: [String: Bool] = [:]
    for n in spelled.sorted() { spellOn[n] = r.nextBool() }
    var hidden = 0.0

    func window(_ node: String, _ k: Int, _ lag: TruthLag) -> Double {
        let v = x[node]!
        func meanOf(_ span: Int) -> Double {
            var s = 0.0
            for i in 1...span { s += v[max(0, k - i)] }
            return s / Double(span)
        }
        let value: Double = switch lag {
        case .sameDay: v[k]
        case .previousDay: v[max(0, k - 1)]
        case .threeDays: meanOf(3)
        case .week: meanOf(7)
        }
        return value / sd[node]!
    }

    for k in 0..<total {
        let day = truthStart.adding(days: k - burnIn)
        let weekend = spec.weekend.contains(day.weekdayIndex)
        hidden = 0.5 * hidden + 0.75.squareRoot() * r.normal()
        for n in spelled.sorted() where r.nextDouble() < 1 / spec.spellDays { spellOn[n]!.toggle() }
        for n in order {
            var pushed = 0.0
            for l in spec.links where l.target == n { pushed += Double(l.sign) * l.strength * window(l.source, k, l.lag) }
            let phi = spec.carry[n] ?? 0
            let innovation = pushed + (1 - (incoming[n] ?? 0)).squareRoot() * r.normal()
            core[n] = phi * core[n]! + (1 - phi * phi).squareRoot() * innovation
            var v = core[n]!
            if weekend { v += weekendShift[n] ?? 0 }
            if spelled.contains(n) { v += spellOn[n]! ? spellShift : -spellShift }
            if spec.hiddenDriver { v += Double(spec.driven[n] ?? 0) * spec.driverLoading * hidden }
            x[n]![k] = v
        }
    }

    var uses: [HabitUse] = []
    var health: [HealthDay] = []
    var moods: [MoodMoment] = []
    var meals: [MealMoment] = []
    var sessions: [SessionMoment] = []
    var weights: [WeightMoment] = []
    var urges: [UrgeMoment] = []
    var checkIns: [UrgeCheckIn] = []

    for d in 0..<spec.days {
        let k = d + burnIn
        let day = truthStart.adding(days: d)
        func at(_ node: String) -> Double { x[node]![k] }
        func time(_ minutes: Int) -> Date { truthTime(day, minutes) }
        let quiet = r.nextDouble() < spec.quietDays

        func feeling(_ minutes: Int) -> (valence: Double, energy: Double) {
            let valence = clampUnit(0.1 + 0.25 * at(TruthNode.valence) + 0.2 * r.normal())
            let energy = clampUnit(0.3 - 0.5 * Double(minutes - 540) / 720 + 0.25 * at(TruthNode.energy) + 0.2 * r.normal())
            return (valence, energy)
        }

        // Habits: always logged.
        let wine = r.nextDouble() < logistic(-0.3 + 1.2 * at(TruthNode.wine))
        let glasses = wine ? 1 + r.poisson(0.8 * exp(0.4 * at(TruthNode.wine))) : 0
        for g in 0..<glasses {
            let minutes = 18 * 60 + 30 + 45 * g + r.nextInt(30)
            uses.append(HabitUse(habitID: "wine", at: time(minutes), measure: 1))
            _ = r.nextInt(4)
            if !quiet, r.nextInt(3) == 0 {
                let f = feeling(minutes)
                moods.append(MoodMoment(at: time(minutes), words: [], pleasantness: f.valence, energy: f.energy))
            }
        }
        let cups = r.poisson(1.6 * exp(0.35 * at(TruthNode.coffee)))
        for c in 0..<cups { uses.append(HabitUse(habitID: "coffee", at: time(7 * 60 + 30 + 120 * c + r.nextInt(60)), measure: 1)) }
        let snack = r.nextDouble() < logistic(1.2 * at(TruthNode.snack))
        if snack { uses.append(HabitUse(habitID: "snack", at: time(15 * 60 + r.nextInt(120)), measure: 1)) }

        // Random prompts: each answered one gives a mood log and a check-in.
        if !quiet {
            let part = 720 / spec.checkInsPerDay
            let lowness = -at(TruthNode.valence) / sd[TruthNode.valence]!
            let answerRate = min(1, max(0.05, spec.answered * (1 - spec.missWhenLow * lowness)))
            for c in 0..<spec.checkInsPerDay {
                let prompted = 540 + part * c + r.nextInt(part)
                if r.nextDouble() >= answerRate { continue }
                let minutes = prompted + r.nextInt(10)
                let urge = 0.8 + 1.5 * Double(minutes - 540) / 720 + 0.8 * at(TruthNode.urge)
                checkIns.append(UrgeCheckIn(at: time(minutes), drawnAt: time(prompted), strength: min(5, max(0, Int(urge.rounded())))))
                let f = feeling(minutes)
                moods.append(MoodMoment(at: time(minutes), words: [], pleasantness: f.valence, energy: f.energy, drawnAt: time(prompted)))
            }
            // A log the person started, at a low moment.
            if r.nextDouble() < 0.15 {
                let minutes = 600 + r.nextInt(600)
                let f = feeling(minutes)
                moods.append(MoodMoment(at: time(minutes), words: [], pleasantness: clampUnit(f.valence - 0.4), energy: f.energy))
            }
            // Noted urges, for Wine in the evening and Snack after lunch.
            for (habit, from, used) in [("wine", 16 * 60, wine), ("snack", 12 * 60, snack)] {
                let noted = r.poisson(0.2 * exp(0.5 * at(TruthNode.urge)))
                for _ in 0..<noted {
                    let minutes = from + r.nextInt(180)
                    let had = used && r.nextDouble() < 0.2
                    let strength = min(5, max(1, Int((2.5 + 0.8 * at(TruthNode.urge) + 0.5 * r.normal()).rounded())))
                    urges.append(UrgeMoment(habitID: habit, at: time(minutes), strength: strength, outcome: had ? .hadOne : r.nextBool() ? .passed : .unknown))
                }
            }
        }

        // Apple Health: last night's sleep, the day's recovery and steps.
        if spec.hasHealth, r.nextDouble() >= spec.healthMissing {
            let sleep = 420 + 45 * at(TruthNode.sleep) + 15 * r.normal()
            _ = r.normal()
            let hrv = max(10, 45 + 8 * at(TruthNode.recovery) + 3 * r.normal())
            let resting = 58 - 3 * at(TruthNode.recovery) + r.normal()
            let steps = max(0, 8000 + 2500 * at(TruthNode.movement) + 800 * r.normal())
            health.append(HealthDay(day: day, sleepMinutes: sleep, hrv: hrv, restingRate: resting, steps: steps))
        }

        if !quiet, r.nextDouble() >= spec.mealsMissing {
            let kcal = 2000 + 300 * at(TruthNode.eating)
            func meal(_ minutes: Int, _ share: Double, caffeineMg: Double? = nil, alcoholG: Double? = nil) {
                meals.append(MealMoment(at: time(minutes), kcal: max(50, share * kcal + 60 * r.normal()), caffeineMg: caffeineMg, alcoholG: alcoholG))
            }
            let caffeine = at(TruthNode.caffeine), alcohol = at(TruthNode.alcohol)
            meal(8 * 60 + r.nextInt(60), 0.25, caffeineMg: min(400, max(0, 80 + 60 * caffeine)))
            meal(13 * 60 + r.nextInt(60), 0.33)
            meal(19 * 60 + r.nextInt(120), 0.42, alcoholG: alcohol > 0.3 ? 14 * (1 + alcohol - 0.3) : nil)
        }

        if [0, 2, 4].contains(day.weekdayIndex) {
            let t = at(TruthNode.training)
            let state: SessionMoment.State = t > -1 ? .done : t > -1.5 ? .partial : .skipped
            let skipped = state == .skipped
            sessions.append(SessionMoment(
                day: day, state: state, at: skipped ? nil : time(17 * 60 + r.nextInt(60)),
                effort: skipped ? nil : min(20, max(6, Int((13 + 2.5 * t).rounded()))))
            )
        }

        if !quiet, r.nextDouble() >= spec.scaleMissing {
            weights.append(WeightMoment(at: time(7 * 60 + r.nextInt(30)), kg: 78 + 1.0 * at(TruthNode.weight) + 0.3 * r.normal()))
        }
    }

    let created = truthTime(truthStart, 0)
    let journal = JournalDays(
        dayModel: truthZone, habits: ["wine", "coffee", "snack"].map { HabitInfo(id: $0, createdAt: created, archived: false) },
        uses: uses)
    return TruthPerson(
        input: InsightsInput(
            today: truthStart.adding(days: spec.days - 1), journal: journal, moods: moods, meals: meals, sessions: sessions,
            weights: weights, habitNames: ["wine": "Wine", "coffee": "Coffee", "snack": "Snack"], urges: urges, checkIns: checkIns,
            health: spec.hasHealth && !health.isEmpty ? health : nil, alcoholHabits: ["wine"], caffeineHabits: ["coffee"]),
        planted: spec.links, drivenPairs: spec.drivenPairs, days: spec.days)
}
