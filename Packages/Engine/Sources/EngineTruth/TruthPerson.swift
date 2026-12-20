import Foundation
import Engine
import Store

// A made-up person whose truth is known (`docs/design/mood/stage-3.md` section 11): every stream the model reads,
// drawn from one hidden day-level state per node, with links planted between nodes at a stated lag and strength.
// The model sees only the rendered streams; the harness alone sees the truth. Written from the Dart generator's
// description, on the engine's one generator, so its draws are its own; `TruthGeneratorCrossCheckTests` holds its
// tables and summary figures to the Dart one's (`fixtures/truth/`).

public enum TruthLag: Int, Hashable, Sendable, CaseIterable {
    case sameDay, previousDay, threeDays, week
}

public struct PlantedLink: Hashable, Sendable {
    public let source: LinkNode
    public let target: LinkNode
    public let lag: TruthLag
    /// On the hidden scale: about the partial correlation with the target's own yesterday held fixed.
    public let strength: Double
    public let sign: Int

    public init(_ source: LinkNode, _ target: LinkNode, _ lag: TruthLag, _ strength: Double, sign: Int = 1) {
        self.source = source
        self.target = target
        self.lag = lag
        self.strength = strength
        self.sign = sign
    }
}

public struct TruthSpec: Sendable {
    public var days = 180
    public var links: [PlantedLink] = []
    /// A shared cause nobody logs, moving pleasantness, sleep, Wine, eating and the urge together.
    public var hiddenDriver = false
    public var driverLoading = 0.4
    public var checkInsPerDay = 3
    public var answered = 0.6
    /// How much less often a prompt is answered per standard deviation the day's pleasantness sits low.
    public var missWhenLow = 0.0
    public var hasHealth = true
    public var healthMissing = 0.15
    public var mealsMissing = 0.15
    public var scaleMissing = 0.3
    public var quietDays = 0.05
    /// The harsh person of `docs/design/mood/stage-2.md` section 9: mood, urge, appetite and weight carry over at
    /// 0.9, spells run longer, the weekend is twice as strong, and days go missing for a reason (check-ins
    /// answered less when low and on weekdays, meals logged less on Wine's days, the scale skipped the morning
    /// after).
    public var harsh = false
    /// How much more often a mood is self-logged per standard deviation the day sits low.
    public var selfLogsWhenLow = 0.0
    /// The chance of a self-logged mood the morning after two glasses or more.
    public var selfLogsAfterHeavyEvening = 0.0

    public init() {}

    public init(days: Int, links: [PlantedLink] = [], hiddenDriver: Bool = false) {
        self.days = days
        self.links = links
        self.hiddenDriver = hiddenDriver
    }
}

public struct TruthPerson: Sendable {
    public let input: InsightsInput
    public let planted: [PlantedLink]
    /// The node pairs a hidden driver ties together, as `Truth.pair` writes them.
    public let drivenPairs: Set<String>
    public let days: Int
}

public enum Truth {
    public static let wine = LinkNode.habit("wine")
    public static let coffee = LinkNode.habit("coffee")
    public static let snack = LinkNode.habit("snack")

    /// In the order the Dart generator draws them.
    static let nodes: [LinkNode] = [
        .sleepAmount, .recovery, .weightTrend, coffee, .caffeine, .moodPleasantness, .moodEnergy, snack, .movement,
        .training, .eatingEnergy, .urge, wine, .alcohol,
    ]

    static func phase(_ node: LinkNode) -> Int {
        switch node {
        case .sleepAmount, .recovery: 0
        case .weightTrend, .caffeine, coffee: 1
        case .alcohol, wine: 3
        default: 2
        }
    }

    /// One at each of the design's strengths and one at 0.80, and a strong one between two streams.
    public static let ci: [PlantedLink] = [
        PlantedLink(wine, .moodPleasantness, .previousDay, 0.80, sign: -1),
        PlantedLink(.urge, snack, .previousDay, 0.40),
        PlantedLink(wine, .eatingEnergy, .previousDay, 0.25),
        PlantedLink(coffee, .moodPleasantness, .sameDay, 0.15),
        PlantedLink(.sleepAmount, .moodEnergy, .sameDay, 0.40),
    ]

    /// Twelve, four of each strength, over the fourteen nodes.
    public static let wide: [PlantedLink] = [
        PlantedLink(wine, .moodPleasantness, .previousDay, 0.40, sign: -1),
        PlantedLink(.sleepAmount, .moodEnergy, .sameDay, 0.40),
        PlantedLink(.urge, snack, .previousDay, 0.40),
        PlantedLink(.training, .recovery, .previousDay, 0.40, sign: -1),
        PlantedLink(wine, .eatingEnergy, .previousDay, 0.25),
        PlantedLink(coffee, .moodEnergy, .sameDay, 0.25),
        PlantedLink(.movement, .moodPleasantness, .previousDay, 0.25),
        PlantedLink(.alcohol, .recovery, .previousDay, 0.25, sign: -1),
        PlantedLink(wine, .weightTrend, .previousDay, 0.15),
        PlantedLink(.caffeine, snack, .sameDay, 0.15),
        PlantedLink(.movement, .eatingEnergy, .previousDay, 0.15),
        PlantedLink(coffee, .moodPleasantness, .sameDay, 0.15),
    ]

    static let driven: [LinkNode: Double] = [.moodPleasantness: -1, .sleepAmount: -1, wine: 1, .eatingEnergy: 1, .urge: 1]

    static let carry: [LinkNode: Double] = [
        .moodPleasantness: 0.6, .moodEnergy: 0.6, .sleepAmount: 0.3, .recovery: 0.6, .movement: 0.4, .training: 0.3,
        .eatingEnergy: 0.3, .caffeine: 0.4, .alcohol: 0.4, .weightTrend: 0.97, .urge: 0.6, wine: 0.3, coffee: 0.3,
        snack: 0.3,
    ]

    /// Fridays and Saturdays, in the node's standard deviations.
    static let weekend: [LinkNode: Double] = [
        wine: 0.8, .alcohol: 0.8, .moodPleasantness: 0.5, snack: 0.3, .sleepAmount: 0.4, .movement: -0.4, .urge: 0.5,
        .eatingEnergy: 0.3,
    ]

    static let spelled: [LinkNode] = [wine, snack]
    static let spellShift = 0.5
    static let burnIn = 30
    public static let start = DayKey(year: 2026, month: 1, day: 5)!
    static let zone = DayModel(timeZone: TimeZone(identifier: "UTC")!)

    public static func name(_ node: LinkNode) -> String {
        if case .habit(let id) = node { return "habit:\(id)" }
        return String(describing: node)
    }

    public static func pair(_ a: LinkNode, _ b: LinkNode) -> String {
        let x = name(a)
        let y = name(b)
        return x <= y ? "\(x)~\(y)" : "\(y)~\(x)"
    }

    public static func person(seed: UInt64, _ spec: TruthSpec) -> TruthPerson {
        var incoming: [LinkNode: Double] = [:]
        for l in spec.links {
            precondition(l.target.canBeTarget, "urges are inputs only")
            precondition(l.lag != .sameDay || phase(l.source) < phase(l.target), "a same-day link runs from an earlier phase")
            incoming[l.target, default: 0] += l.strength * l.strength
        }
        precondition(incoming.values.allSatisfy { $0 < 1 }, "too much planted")

        var r = SplitMix64(seed: seed)
        let order = nodes.enumerated().sorted { a, b in
            phase(a.element) != phase(b.element) ? phase(a.element) < phase(b.element) : a.offset < b.offset
        }.map(\.element)
        let total = spec.days + burnIn
        let weekendScale = spec.harsh ? 2.0 : 1.0
        let slow: Set<LinkNode> = [.moodPleasantness, .urge, .eatingEnergy]

        var sd: [LinkNode: Double] = [:]
        for n in nodes {
            let w = (weekend[n] ?? 0) * weekendScale
            let driver = spec.hiddenDriver && driven[n] != nil ? spec.driverLoading * spec.driverLoading : 0
            let spell = spelled.contains(n) ? spellShift * spellShift : 0
            sd[n] = (1 + w * w * (2.0 / 7) * (5.0 / 7) + driver + spell).squareRoot()
        }
        var x: [LinkNode: [Double]] = [:]
        var core: [LinkNode: Double] = [:]
        for n in nodes {
            x[n] = [Double](repeating: 0, count: total)
            core[n] = 0
        }
        var spellOn: [LinkNode: Bool] = [:]
        for n in spelled { spellOn[n] = r.next() >> 63 == 1 }
        var hidden = 0.0

        func window(_ node: LinkNode, _ k: Int, _ lag: TruthLag) -> Double {
            let v = x[node]!
            func mean(_ span: Int) -> Double {
                var s = 0.0
                for i in 1...span { s += v[max(0, k - i)] }
                return s / Double(span)
            }
            let value: Double
            switch lag {
            case .sameDay: value = v[k]
            case .previousDay: value = v[max(0, k - 1)]
            case .threeDays: value = mean(3)
            case .week: value = mean(7)
            }
            return value / sd[node]!
        }

        for k in 0..<total {
            let weekday = start.adding(days: k - burnIn).weekdayIndex
            let isWeekend = weekday == 4 || weekday == 5
            hidden = 0.5 * hidden + 0.75.squareRoot() * r.normal()
            for n in spelled where r.unit() < (spec.harsh ? 1.0 / 17 : 1.0 / 14) { spellOn[n]!.toggle() }
            for n in order {
                var pushed = 0.0
                for l in spec.links where l.target == n {
                    pushed += Double(l.sign) * l.strength * window(l.source, k, l.lag)
                }
                let phi = spec.harsh && slow.contains(n) ? 0.9 : (carry[n] ?? 0)
                let innovation = pushed + (1 - (incoming[n] ?? 0)).squareRoot() * r.normal()
                core[n] = phi * core[n]! + (1 - phi * phi).squareRoot() * innovation
                var v = core[n]!
                if isWeekend { v += (weekend[n] ?? 0) * weekendScale }
                if spelled.contains(n) { v += spellOn[n]! ? spellShift : -spellShift }
                if spec.hiddenDriver { v += (driven[n] ?? 0) * spec.driverLoading * hidden }
                x[n]![k] = v
            }
        }

        var uses: [HabitUse] = []
        var moods: [MoodMoment] = []
        var prompts: [PromptMoment] = []
        var urges: [UrgeMoment] = []
        var meals: [MealMoment] = []
        var sessions: [SessionMoment] = []
        var weights: [WeightMoment] = []
        var health: [HealthDay] = []
        var heavyEveningBefore = false
        var wineBefore = false

        for d in 0..<spec.days {
            let k = d + burnIn
            let day = start.adding(days: d)
            let weekday = day.weekdayIndex
            func at(_ node: LinkNode) -> Double { x[node]![k] }
            func time(_ minutes: Int) -> Date { zone.start(of: day).addingTimeInterval(Double(minutes) * 60) }
            let quiet = r.unit() < spec.quietDays
            func feeling(_ minutes: Int) -> (pleasantness: Double, energy: Double) {
                let p = 0.1 + 0.25 * at(.moodPleasantness) + 0.2 * r.normal()
                let slope = 0.5 * Double(minutes - 540) / 720
                let e = 0.3 - slope + 0.25 * at(.moodEnergy) + 0.2 * r.normal()
                return (min(1, max(-1, p)), min(1, max(-1, e)))
            }

            // Habits are always logged.
            let hadWine = r.unit() < logistic(-0.3 + 1.2 * at(wine))
            let glasses = hadWine ? 1 + r.poisson(0.8 * exp(0.4 * at(wine))) : 0
            for g in 0..<glasses {
                let minutes = 18 * 60 + 30 + 45 * g + r.below(30)
                uses.append(HabitUse(habitID: "wine", at: time(minutes), measure: 1))
                if !quiet && r.below(3) == 0 {
                    let f = feeling(minutes)
                    moods.append(MoodMoment(at: time(minutes), pleasantness: f.pleasantness, energy: f.energy, source: .selfLogged))
                }
            }
            var cups = r.poisson(1.6 * exp(0.35 * at(coffee)))
            // The journal starts at its first entry.
            if d == 0 { cups = max(1, cups) }
            for c in 0..<cups {
                uses.append(HabitUse(habitID: "coffee", at: time(7 * 60 + 30 + 120 * c + r.below(60)), measure: 1))
            }
            let hadSnack = r.unit() < logistic(1.2 * at(snack))
            if hadSnack { uses.append(HabitUse(habitID: "snack", at: time(15 * 60 + r.below(120)), measure: 1)) }

            if !quiet {
                let part = 720 / spec.checkInsPerDay
                let lowness = -at(.moodPleasantness) / sd[.moodPleasantness]!
                let missing = spec.harsh ? max(spec.missWhenLow, 0.5) : spec.missWhenLow
                var rate = spec.answered * (1 - missing * lowness)
                if spec.harsh && weekday < 4 { rate *= 0.8 }
                rate = min(1, max(0.05, rate))
                for c in 0..<spec.checkInsPerDay {
                    let prompted = 540 + part * c + r.below(part)
                    let odds = 1 / Double(part)
                    if r.unit() >= rate {
                        prompts.append(PromptMoment(at: time(prompted), odds: odds, answered: false))
                        continue
                    }
                    let minutes = prompted + r.below(10)
                    let urge = 0.8 + 1.5 * Double(minutes - 540) / 720 + 0.8 * at(.urge)
                    let strength = min(5, max(0, Int(urge.rounded())))
                    prompts.append(PromptMoment(at: time(prompted), odds: odds, answered: true, urge: strength))
                    let f = feeling(minutes)
                    moods.append(MoodMoment(
                        at: time(minutes), pleasantness: f.pleasantness, energy: f.energy, source: .drawn,
                        drawnAt: time(prompted), odds: odds))
                }
                // A log the person started, at a low moment.
                if r.unit() < min(1, 0.15 * exp(spec.selfLogsWhenLow * lowness)) {
                    let minutes = 600 + r.below(600)
                    let f = feeling(minutes)
                    moods.append(MoodMoment(
                        at: time(minutes), pleasantness: max(-1, f.pleasantness - 0.4), energy: f.energy, source: .selfLogged))
                }
                if heavyEveningBefore && r.unit() < spec.selfLogsAfterHeavyEvening {
                    let minutes = 480 + r.below(120)
                    let f = feeling(minutes)
                    moods.append(MoodMoment(
                        at: time(minutes), pleasantness: max(-1, f.pleasantness - 0.4), energy: f.energy, source: .selfLogged))
                }
                for (habit, from, used) in [("wine", 16 * 60, hadWine), ("snack", 12 * 60, hadSnack)] {
                    let noted = r.poisson(0.2 * exp(0.5 * at(.urge)))
                    for _ in 0..<noted {
                        let minutes = from + r.below(180)
                        let had = used && r.unit() < 0.2
                        let strength = (2.5 + 0.8 * at(.urge) + 0.5 * r.normal()).rounded()
                        let passed = r.next() >> 63 == 1
                        urges.append(UrgeMoment(
                            habitID: habit, at: time(minutes), strength: min(5, max(1, Int(strength))),
                            outcome: had ? .hadOne : (passed ? .passed : .unknown)))
                    }
                }
            }

            if spec.hasHealth && r.unit() >= spec.healthMissing {
                var values: [HealthMeasure: Double] = [:]
                values[.sleepAsleep] = 420 + 45 * at(.sleepAmount) + 15 * r.normal()
                values[.sleepOnset] = 690 + 30 * r.normal()
                values[.hrv] = max(10, 45 + 8 * at(.recovery) + 3 * r.normal())
                values[.restingHeartRate] = 58 - 3 * at(.recovery) + r.normal()
                values[.stepCount] = max(0, 8000 + 2500 * at(.movement) + 800 * r.normal())
                health.append(HealthDay(day: day, values: values))
            }

            let mealsMissing = spec.mealsMissing + (spec.harsh && hadWine ? 0.3 : 0)
            if !quiet && r.unit() >= mealsMissing {
                let kcal = 2000 + 300 * at(.eatingEnergy)
                func meal(_ minutes: Int, _ share: Double, caffeineMg: Double? = nil, alcoholG: Double? = nil) {
                    meals.append(MealMoment(
                        at: time(minutes), kcal: max(50, share * kcal + 60 * r.normal()), caffeineMg: caffeineMg,
                        alcoholG: alcoholG))
                }
                let caffeine = at(.caffeine)
                let alcohol = at(.alcohol)
                meal(8 * 60 + r.below(60), 0.25, caffeineMg: min(400, max(0, 80 + 60 * caffeine)))
                meal(13 * 60 + r.below(60), 0.33)
                meal(19 * 60 + r.below(120), 0.42, alcoholG: alcohol > 0.3 ? 14 * (1 + alcohol - 0.3) : nil)
            }

            if weekday == 0 || weekday == 2 || weekday == 4 {
                let t = at(.training)
                let state: SessionMoment.State = t > -1 ? .done : (t > -1.5 ? .partial : .skipped)
                let effort = min(20, max(6, (13 + 2.5 * t).rounded()))
                sessions.append(SessionMoment(day: day, state: state, effort: state == .skipped ? nil : effort))
            }

            let scaleMissing = spec.harsh && wineBefore ? 0.6 : spec.scaleMissing
            if !quiet && r.unit() >= scaleMissing {
                weights.append(WeightMoment(at: time(7 * 60 + r.below(30)), kg: 78 + at(.weightTrend) + 0.3 * r.normal()))
            }
            heavyEveningBefore = glasses >= 2
            wineBefore = hadWine
        }

        let today = start.adding(days: spec.days - 1)
        let created = zone.start(of: start)
        let habits = ["wine", "coffee", "snack"].map { HabitInfo(id: $0, createdAt: created, archived: false) }
        let input = InsightsInput(
            today: today, journal: JournalDays(dayModel: zone, habits: habits, uses: uses), moods: moods,
            prompts: prompts, urges: urges, meals: meals, sessions: sessions, weights: weights,
            health: spec.hasHealth && !health.isEmpty ? health : nil)
        var pairs: Set<String> = []
        if spec.hiddenDriver {
            for a in driven.keys { for b in driven.keys where a != b { pairs.insert(pair(a, b)) } }
        }
        return TruthPerson(input: input, planted: spec.links, drivenPairs: pairs, days: spec.days)
    }

    static func logistic(_ x: Double) -> Double { 1 / (1 + exp(-x)) }
}
