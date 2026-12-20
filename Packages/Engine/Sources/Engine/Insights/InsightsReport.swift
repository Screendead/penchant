import Foundation
import Store

// The one report every reader takes (`insights-and-models.md` section 2): Today's strip, Patterns, a habit's page,
// the weekly card, Needs and both coach tiers. Nothing else computes a pattern.

/// A finding as a reader shows it. Its words are made from its kind and numbers by `PatternWords`, never typed.
public struct Pattern: Hashable, Sendable, Identifiable {
    /// Stable across runs for one pair and lag, so "new" and "Not useful" hold.
    public let id: String
    public let link: Link
    /// Not shown in the previous kept report.
    public let isNew: Bool

    public init(id: String, link: Link, isNew: Bool) {
        self.id = id
        self.link = link
        self.isNew = isNew
    }

    /// The habits it is about, for a habit's page.
    public var habitIDs: [String] {
        [link.source, link.target].compactMap { if case .habit(let id) = $0 { id } else { nil } }
    }
}

/// "Not clear yet": one per habit with nothing shown, naming the measure, the numbers and what would help.
public struct NotClear: Hashable, Sendable {
    public let habitID: String
    /// The pair nearest to being shown.
    public let link: Link
    /// What would help, as a count the words name: "9 more tagged nights".
    public let needs: Int?
    /// The source it waits for, when that is what is missing.
    public let wants: InsightSource?

    public init(habitID: String, link: Link, needs: Int? = nil, wants: InsightSource? = nil) {
        self.habitID = habitID
        self.link = link
        self.needs = needs
        self.wants = wants
    }
}

/// A comparison left out, and why.
public struct Unavailable: Hashable, Sendable {
    public enum Reason: String, Hashable, Sendable { case notConnected, noData }

    public let node: LinkNode
    public let source: InsightSource
    public let reason: Reason

    public init(node: LinkNode, source: InsightSource, reason: Reason) {
        self.node = node
        self.source = source
        self.reason = reason
    }
}

public struct InsightsReport: Hashable, Sendable {
    /// Rises on any change to these types; a kept report of another format reads as absent.
    public static let currentFormat = 1

    public let asOf: DayKey
    public let format: Int
    /// Shown, ranked. Empty until the model has passed its gates.
    public let patterns: [Pattern]
    /// By habit id.
    public let notClear: [String: NotClear]
    /// "What your journal shows": labelled, untested, outside every family.
    public let descriptions: [Description]
    /// What changed and when.
    public let changes: [Chapter]
    public let unavailable: [Unavailable]
    /// Days of data behind the model's part; the strip's "Patterns need 90 days. You have 41." reads it.
    public let modelDays: Int

    public init(
        asOf: DayKey, patterns: [Pattern] = [], notClear: [String: NotClear] = [:], descriptions: [Description] = [],
        changes: [Chapter] = [], unavailable: [Unavailable] = [], modelDays: Int = 0
    ) {
        self.asOf = asOf
        self.format = Self.currentFormat
        self.patterns = patterns
        self.notClear = notClear
        self.descriptions = descriptions
        self.changes = changes
        self.unavailable = unavailable
        self.modelDays = modelDays
    }

    public func patterns(for habitID: String) -> [Pattern] { patterns.filter { $0.habitIDs.contains(habitID) } }

    public func descriptions(for habitID: String) -> [Description] { descriptions.filter { $0.habitID == habitID } }
}

public enum InsightsEngine {
    /// The whole report. Runs off the main actor, never on a page opening.
    public static func report(_ input: InsightsInput) -> InsightsReport {
        let run = LinkModel.run(input)
        let found = LinkModel.passedItsGates ? patterns(run, previous: input.previous) : []
        let refusals = LinkModel.passedItsGates ? notClear(run, input: input, shown: found) : [:]
        let habits = input.journal.habits.filter { !$0.archived }
        let described = habits.flatMap { input.journal.descriptions($0.id, today: input.today) }
        return InsightsReport(
            asOf: input.today, patterns: found, notClear: refusals, descriptions: described,
            changes: Chapters.find(input), unavailable: LinkModel.passedItsGates ? unavailable(input) : [],
            modelDays: run.days)
    }

    static func id(_ link: Link) -> String {
        "\(name(link.source))>\(name(link.target))@\(link.lag?.rawValue ?? "unclear")"
    }

    static func name(_ node: LinkNode) -> String {
        if case .habit(let id) = node { return "habit:\(id)" }
        return String(describing: node)
    }

    /// Tested and consistent links only, strongest first against their own interval.
    static func patterns(_ run: ModelRun, previous: InsightsReport?) -> [Pattern] {
        let before = Set(previous?.patterns.map(\.id) ?? [])
        return run.links.filter { $0.grade == .tested || $0.grade == .consistent }
            .sorted { $0.falseSignRate < $1.falseSignRate }
            .map { Pattern(id: id($0), link: $0, isNew: previous != nil && !before.contains(id($0))) }
    }

    /// The patterns owner defines which pair a habit's refusal names and what would help.
    static func notClear(_ run: ModelRun, input: InsightsInput, shown: [Pattern]) -> [String: NotClear] { [:] }

    static func unavailable(_ input: InsightsInput) -> [Unavailable] {
        var out: [Unavailable] = []
        if !input.connected(.health) {
            out += [LinkNode.sleepAmount, .recovery, .movement].map { Unavailable(node: $0, source: .health, reason: .notConnected) }
        }
        if !input.connected(.calendar) { out.append(Unavailable(node: .load, source: .calendar, reason: .notConnected)) }
        return out
    }
}
