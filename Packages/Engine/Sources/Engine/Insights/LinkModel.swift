import Foundation
import Store

// The new statistics model's seam: one model of what affects what (`docs/design/mood/stage-3.md`, design
// `docs/design/mood/engine.md` variant A), built once, in Swift. This file is its interface; the model owner fills
// `LinkModel.run`. Readers never see a `Link`: they take `Pattern` values from `InsightsReport`.

/// A part of a person's life the model links. Grouped nodes only; fine nodes open under a shown grouped link.
public enum LinkNode: Hashable, Sendable {
    case sleepAmount, sleepTiming, recovery, movement, training
    case eatingEnergy, eatingTiming, caffeine, alcohol
    case habit(String)
    case moodPleasantness, moodEnergy, weightTrend
    /// Calendar busy time. Reminders are not read.
    case load
    /// Check-in strength at drawn moments and noted urges.
    case urge
    /// The ladder step the chosen apps passed. In no run while `LinkModel.comparesScreenTime` is false, and joins
    /// only once that many days hold a ladder step, however long the journal.
    case screenTime

    /// Urges are inputs only.
    public var canBeTarget: Bool { self != .urge }

    /// The fewest days of data before the node joins the model.
    public var fromDays: Int {
        switch self {
        case .sleepTiming, .eatingTiming, .load: 180
        default: 90
        }
    }
}

/// Where in the target's past the source sat. Each window ends strictly before the target's moment.
public enum LagWindow: String, Hashable, Sendable, CaseIterable {
    case sameDay, previousDay, threeDays, week, twoHours, eightHours

    /// The windows a pair is tested across with this many days of data.
    public static func windows(days: Int) -> [LagWindow] {
        if days >= 365 { return allCases }
        if days >= 180 { return [.sameDay, .previousDay, .threeDays, .week] }
        return [.sameDay, .previousDay]
    }
}

public enum LinkGrade: String, Hashable, Sendable {
    /// The person's own experiment confirmed it. Experiments are cut from the first build, so nothing reaches it.
    case tested
    /// Shown as a finding.
    case consistent
    /// Leaning; shown as "still learning" with no size, never to the coach.
    case early
}

/// The checks a link must pass to be shown as a finding, and so the reasons it is not.
public enum LinkCheck: String, Hashable, Sendable, CaseIterable {
    /// Local false sign rate at most the calibrated line.
    case falseSignRate
    /// The effect at or above the node's floor.
    case floor
    /// The 7-day block bootstrap interval excludes zero.
    case interval
    /// The sign survives leaving out each week in turn.
    case weeks
    /// Too few rows for the pair.
    case days
}

/// What was held fixed, which the card says.
public enum HeldFixed: String, Hashable, Sendable {
    /// Under 180 days: weekday, trend and period, cycle phase, the target's and the source's previous value, each
    /// habit's day-before use, plan changes.
    case basics
    /// From 180 days: yesterday's value of every grouped node as well.
    case everyNode
}

public struct Link: Hashable, Sendable {
    public let source: LinkNode
    public let target: LinkNode
    /// Where the weight sits; nil when it is split and the timing is unclear.
    public let lag: LagWindow?
    /// False for a same-phase link with no timestamps between the two.
    public let directed: Bool
    /// In the target's own units (minutes of sleep, units of a habit), signed: from a day the source sat one
    /// standard deviation low to a day it sat one high.
    public let effect: Double
    public let interval: ClosedRange<Double>
    public let falseSignRate: Double
    public let grade: LinkGrade?
    /// Empty for a consistent link.
    public let failed: [LinkCheck]
    public let rows: Int
    public let heldFixed: HeldFixed
    /// For a mood node: how many drawn check-ins and self-logged moods entered.
    public let drawnMoods: Int
    public let selfLoggedMoods: Int
    /// The pair's one test across its windows, signed, on the normal scale: what the shrinkage read.
    public let score: Double

    public init(
        source: LinkNode, target: LinkNode, lag: LagWindow?, directed: Bool, effect: Double,
        interval: ClosedRange<Double>, falseSignRate: Double, grade: LinkGrade?, failed: [LinkCheck], rows: Int,
        heldFixed: HeldFixed, drawnMoods: Int = 0, selfLoggedMoods: Int = 0, score: Double = 0
    ) {
        self.source = source
        self.target = target
        self.lag = lag
        self.directed = directed
        self.effect = effect
        self.interval = interval
        self.falseSignRate = falseSignRate
        self.grade = grade
        self.failed = failed
        self.rows = rows
        self.heldFixed = heldFixed
        self.drawnMoods = drawnMoods
        self.selfLoggedMoods = selfLoggedMoods
        self.score = score
    }
}

public struct ModelRun: Hashable, Sendable {
    /// Every grouped pair judged, shown or not.
    public let links: [Link]
    /// Days of data the run had.
    public let days: Int
    /// Stopped past `LinkModel.abandonAfterSeconds`; the kept report stands.
    public let abandoned: Bool

    public init(links: [Link], days: Int, abandoned: Bool = false) {
        self.links = links
        self.days = days
        self.abandoned = abandoned
    }
}

/// The three switches the report reads, so a test can hold the first shut with the other two open.
public struct ModelGates: Hashable, Sendable {
    public var passed: Bool
    public var showsNotClear: Bool
    public var comparesScreenTime: Bool

    public init(passed: Bool, showsNotClear: Bool, comparesScreenTime: Bool) {
        self.passed = passed
        self.showsNotClear = showsNotClear
        self.comparesScreenTime = comparesScreenTime
    }

    public static let shipped = ModelGates(
        passed: LinkModel.passedItsGates, showsNotClear: InsightsEngine.showsNotClear,
        comparesScreenTime: LinkModel.comparesScreenTime)
}

public enum LinkModel {
    /// Fits from this many days; links seen before `showsFromDays` are graded early.
    public static let fitsFromDays = 42
    public static let showsFromDays = 90
    /// A run past this is abandoned and the kept report stands.
    public static let abandonAfterSeconds = 10.0

    /// True once the model has met every gate of the truth harness and its null simulations in the scheduled job,
    /// and Jack has seen the replay on his journal. While false no finding and no refusal reaches any reader.
    public static let passedItsGates = false

    /// Whether self-logged moods enter the mood nodes. False until their null simulation holds the false-alarm
    /// line with made-up people who log more on bad days; until then they show only as descriptions.
    public static let selfLoggedMoodsCount = false

    public static func days(of input: InsightsInput) -> Int {
        let first = input.journal.habits.compactMap { input.journal.span(of: $0.id)?.lowerBound }.min()
        return first.map { $0.days(to: input.today) + 1 } ?? 0
    }

    /// Whether Screen Time's ladder is a thing compared. The false-alarm line is set for a fixed list of things
    /// compared, so it goes true only before a calibration run, never after one.
    public static let comparesScreenTime = false

    /// The local false sign rate a shown link stays under. Null calibration sets it; it is never fitted to a run.
    public static let falseSignLine = 0.05
    /// A pair this near the line that fails one check is "still learning".
    public static let earlyLine = 0.20
    /// A shown effect is at least this share of the target's own day-to-day spread, between a day the source sat
    /// one standard deviation low and a day it sat one high.
    public static let floorShare = 0.5
    public static let bootstrapReplicates = 2000
    public static let bootstrapBlockDays = 7

    /// What the report carries: nothing until the model has passed, so no reader pays for a fit nobody is shown.
    public static func run(
        _ input: InsightsInput, generator: SplitMix64 = SplitMix64(seed: 1), gates: ModelGates = .shipped
    ) -> ModelRun {
        guard gates.passed else { return ModelRun(links: [], days: days(of: input)) }
        return fit(input, generator: generator, screenTime: gates.comparesScreenTime)
    }

    /// The model itself: every grouped pair judged. Every seeded draw comes from `generator`, so a run repeats
    /// across builds.
    public static func fit(
        _ input: InsightsInput, generator: SplitMix64 = SplitMix64(seed: 1), selfLoggedMoods: Bool = selfLoggedMoodsCount,
        screenTime: Bool = comparesScreenTime
    ) -> ModelRun {
        let had = days(of: input)
        guard had >= fitsFromDays else { return ModelRun(links: [], days: had) }
        let started = ContinuousClock.now
        let table = ModelTable(input, selfLoggedMoods: selfLoggedMoods, screenTime: screenTime)
        let nodes = table.nodes
        guard nodes.count >= 2 else { return ModelRun(links: [], days: had) }
        let standard = nodes.map { node -> Standardised in
            let amount: Bool
            switch node {
            case .habit, .caffeine, .alcohol: amount = true
            default: amount = false
            }
            return Standardised(table.values[node]!, amount: amount)
        }
        let habits = nodes.indices.filter { if case .habit = nodes[$0] { true } else { false } }
        let everyNode = had >= 180
        let windows = LagWindow.windows(days: had).filter { $0 != .twoHours && $0 != .eightHours }
        var pairs: [PairFit] = []
        for target in nodes.indices where nodes[target].canBeTarget {
            if ContinuousClock.now - started > .seconds(abandonAfterSeconds) {
                return ModelRun(links: [], days: had, abandoned: true)
            }
            let frame = TargetFrame(
                target: target, nodes: standard, habits: habits, days: table.days, planChanges: input.planChanges,
                everyNode: everyNode)
            for source in nodes.indices where source != target {
                let before = table.phase[nodes[source]]!
                let after = table.phase[nodes[target]]!
                // A window ends before the target's moment: a later phase of the same day cannot be a cause.
                let tried = windows.filter { $0 != .sameDay || before <= after }
                pairs.append(frame.pair(source: source, windows: tried, samePhase: before == after))
            }
        }
        let judged = pairs.indices.filter { !pairs[$0].fits.isEmpty }
        let rates = Shrinkage.falseSignRates(judged.map { pairs[$0].score })
        var rateOf = [Double](repeating: 1, count: pairs.count)
        for (n, i) in judged.enumerated() { rateOf[i] = rates[n] }
        var draws = generator
        let links = pairs.indices.map { i -> Link in
            link(pairs[i], rate: rateOf[i], nodes: nodes, standard: standard, table: table, had: had, everyNode: everyNode, draws: &draws)
        }
        return ModelRun(links: links, days: had)
    }

    static func link(
        _ pair: PairFit, rate: Double, nodes: [LinkNode], standard: [Standardised], table: ModelTable, had: Int,
        everyNode: Bool, draws: inout SplitMix64
    ) -> Link {
        let source = nodes[pair.source]
        let target = nodes[pair.target]
        let held: HeldFixed = everyNode ? .everyNode : .basics
        let isMood = target == .moodPleasantness || target == .moodEnergy || source == .moodPleasantness || source == .moodEnergy
        let drawn = isMood ? table.drawnMoods : 0
        let chosen = isMood ? table.selfLoggedMoods : 0
        guard let best = pair.best else {
            return Link(
                source: source, target: target, lag: nil, directed: true, effect: 0, interval: 0...0, falseSignRate: 1,
                grade: nil, failed: [.days], rows: pair.rowsSeen, heldFixed: held, drawnMoods: drawn, selfLoggedMoods: chosen)
        }
        // From a low day of the source to a high one, in the target's own units.
        let unit = 2 * best.sourceSpread * standard[pair.target].spread
        var failed: [LinkCheck] = []
        if rate > falseSignLine { failed.append(.falseSignRate) }
        if abs(best.beta) * 2 * best.sourceSpread < floorShare * best.targetLeftSpread { failed.append(.floor) }
        var low = best.beta - 1.96 * best.se
        var high = best.beta + 1.96 * best.se
        if rate <= earlyLine {
            let blocks = weekSums(best)
            let range = bootstrap(blocks, draws: &draws)
            low = range.lowerBound
            high = range.upperBound
            if low <= 0 && high >= 0 { failed.append(.interval) }
            if !signSurvivesEachWeek(blocks) { failed.append(.weeks) }
        }
        let grade: LinkGrade?
        if failed.isEmpty {
            grade = had >= showsFromDays ? .consistent : .early
        } else {
            grade = rate <= earlyLine && failed.count == 1 ? .early : nil
        }
        let weight = pair.fits.reduce(0) { $0 + $1.score * $1.score }
        let settled = weight > 0 && best.score * best.score / weight >= 0.5
        let lag: LagWindow? = settled ? best.window : nil
        return Link(
            source: source, target: target, lag: lag, directed: !(lag == .sameDay && pair.samePhase),
            effect: best.beta * unit, interval: (low * unit)...(high * unit), falseSignRate: rate, grade: grade,
            failed: failed, rows: best.rows.count, heldFixed: held, drawnMoods: drawn, selfLoggedMoods: chosen,
            score: pair.score)
    }

    /// Per block of days, what the slope's top and bottom sum to, so a resample or a week left out is a sum of
    /// blocks.
    static func weekSums(_ fit: WindowFit) -> [(top: Double, bottom: Double)] {
        var sums: [Int: (top: Double, bottom: Double)] = [:]
        for (i, d) in fit.rows.enumerated() {
            let block = d / bootstrapBlockDays
            let held = sums[block] ?? (0, 0)
            sums[block] = (held.top + fit.sourceLeft[i] * fit.targetLeft[i], held.bottom + fit.sourceLeft[i] * fit.source[i])
        }
        return sums.keys.sorted().map { sums[$0]! }
    }

    /// The 7-day block bootstrap's 95% interval for the slope.
    static func bootstrap(_ blocks: [(top: Double, bottom: Double)], draws: inout SplitMix64) -> ClosedRange<Double> {
        guard blocks.count > 1 else { return 0...0 }
        var slopes: [Double] = []
        slopes.reserveCapacity(bootstrapReplicates)
        for _ in 0..<bootstrapReplicates {
            var top = 0.0
            var bottom = 0.0
            for _ in blocks.indices {
                let pick = blocks[draws.below(blocks.count)]
                top += pick.top
                bottom += pick.bottom
            }
            if bottom > 0 { slopes.append(top / bottom) }
        }
        guard slopes.count > 40 else { return 0...0 }
        slopes.sort()
        let low = slopes[Int(0.025 * Double(slopes.count))]
        let high = slopes[min(slopes.count - 1, Int(0.975 * Double(slopes.count)))]
        return low...high
    }

    static func signSurvivesEachWeek(_ blocks: [(top: Double, bottom: Double)]) -> Bool {
        let top = blocks.reduce(0) { $0 + $1.top }
        let bottom = blocks.reduce(0) { $0 + $1.bottom }
        guard bottom > 0, top != 0 else { return false }
        return blocks.allSatisfy { block in
            let rest = bottom - block.bottom
            return rest > 0 && ((top - block.top) / rest > 0) == (top / bottom > 0)
        }
    }
}

/// The one portable generator every draw in the engine uses (`insights-and-models.md` section 12).
public struct SplitMix64: RandomNumberGenerator, Hashable, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
