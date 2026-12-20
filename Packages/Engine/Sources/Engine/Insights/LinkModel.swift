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
    /// In the target's own units a day (minutes of sleep, units of a habit), signed.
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

    public init(
        source: LinkNode, target: LinkNode, lag: LagWindow?, directed: Bool, effect: Double,
        interval: ClosedRange<Double>, falseSignRate: Double, grade: LinkGrade?, failed: [LinkCheck], rows: Int,
        heldFixed: HeldFixed, drawnMoods: Int = 0, selfLoggedMoods: Int = 0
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
    }
}

public struct ModelRun: Hashable, Sendable {
    /// Every grouped pair judged, shown or not.
    public let links: [Link]
    /// Days of data the run had.
    public let days: Int

    public init(links: [Link], days: Int) {
        self.links = links
        self.days = days
    }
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

    /// Every seeded draw comes from `generator`, so a run repeats across builds.
    public static func run(_ input: InsightsInput, generator: SplitMix64 = SplitMix64(seed: 1)) -> ModelRun {
        ModelRun(links: [], days: days(of: input))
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
