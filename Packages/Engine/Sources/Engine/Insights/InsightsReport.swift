import Foundation
import Store

// The one report every reader takes (`insights-and-models.md` section 2): Today's strip, Patterns, a habit's page,
// the weekly card, Needs and both coach tiers. Nothing else computes a pattern.

/// A finding as a reader shows it. Its words are made from its kind and numbers by `PatternWords`, never typed.
public struct Pattern: Hashable, Sendable, Identifiable {
    /// Stable across runs for one pair and lag, so "new" and "Not useful" hold.
    public let id: String
    public let link: Link
    /// Not in the previous kept report, or new there and its card not shown since.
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
    /// Days of data still needed before anything can be shown; nil once the model has them.
    public let needs: Int?
    /// The source it waits for, when that is what is missing.
    public let wants: InsightSource?

    public init(habitID: String, link: Link, needs: Int? = nil, wants: InsightSource? = nil) {
        self.habitID = habitID
        self.link = link
        self.needs = needs
        self.wants = wants
    }

    /// The one check the line names. Too few days comes first whenever it is part of why: no other check can
    /// show the pair until then.
    public var reason: LinkCheck {
        if needs != nil || link.failed.isEmpty || link.failed.contains(.days) { return .days }
        return PatternWords.checkOrder.first(where: link.failed.contains) ?? .days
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
    public static let currentFormat = 3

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
    /// Whether "not clear yet" lines reach the report once the model has passed.
    public static let showsNotClear = false

    /// The whole report. Runs off the main actor, never on a page opening.
    public static func report(_ input: InsightsInput, gates: ModelGates = .shipped) -> InsightsReport {
        let run = LinkModel.run(input, gates: gates)
        let found = gates.passed ? patterns(run, previous: input.previous, seen: input.seen) : []
        let refusals = gates.passed && gates.showsNotClear ? notClear(run, input: input, shown: found) : [:]
        let habits = input.journal.habits.filter { !$0.archived }
        let described = unrepeated(habits.flatMap { input.descriptions($0.id) }, shown: found)
        return InsightsReport(
            asOf: input.today, patterns: found, notClear: refusals, descriptions: described,
            changes: Chapters.find(input), unavailable: gates.passed ? unavailable(input) : [],
            modelDays: run.days)
    }

    static func id(_ link: Link) -> String {
        "\(name(link.source))>\(name(link.target))@\(link.lag?.rawValue ?? "unclear")"
    }

    static func name(_ node: LinkNode) -> String {
        if case .habit(let id) = node { return "habit:\(id)" }
        return String(describing: node)
    }

    /// Tested and consistent links only: tested first, then the lowest false sign rate, then the effect furthest
    /// from zero against its interval's width, then the id, so a rerun ranks alike. With no kept report nothing is
    /// new, so a first run does not call everything new.
    static func patterns(_ run: ModelRun, previous: InsightsReport?, seen: Set<String>) -> [Pattern] {
        let shown = run.links.filter { $0.grade == .tested || $0.grade == .consistent }.sorted(by: ranksAbove)
        return shown.map { link in
            Pattern(id: id(link), link: link, isNew: isNew(id(link), previous: previous, seen: seen))
        }
    }

    public static func isNew(_ id: String, previous: InsightsReport?, seen: Set<String>) -> Bool {
        guard let previous else { return false }
        guard let before = previous.patterns.first(where: { $0.id == id }) else { return true }
        return before.isNew && !seen.contains(id)
    }

    /// The descriptions a shown finding does not already say: none about the same habit and, on the same day,
    /// the same measure.
    public static func unrepeated(_ descriptions: [Description], shown: [Pattern]) -> [Description] {
        descriptions.filter { d in
            !shown.contains { p in
                guard p.link.lag == nil || p.link.lag == .sameDay else { return false }
                let habit = LinkNode.habit(d.habitID)
                let other: LinkNode
                if p.link.source == habit {
                    other = p.link.target
                } else if p.link.target == habit {
                    other = p.link.source
                } else {
                    return false
                }
                return d.repeats.contains(other)
            }
        }
    }

    static func ranksAbove(_ a: Link, _ b: Link) -> Bool {
        let at = a.grade == .tested
        let bt = b.grade == .tested
        if at != bt { return at }
        if a.falseSignRate != b.falseSignRate { return a.falseSignRate < b.falseSignRate }
        let sa = sharpness(a)
        let sb = sharpness(b)
        if sa != sb { return sa > sb }
        return utf16Less(id(a), id(b))
    }

    static func sharpness(_ link: Link) -> Double {
        let width: Double = link.interval.upperBound - link.interval.lowerBound
        return width > 0 ? abs(link.effect) / width : abs(link.effect)
    }

    /// For each habit with nothing shown, the judged pair about it that came closest: fewest failed checks, then
    /// the lowest false sign rate. It carries the days still needed while the model is short of them, and the
    /// source it waits for when the pair's other side is a source not connected.
    static func notClear(_ run: ModelRun, input: InsightsInput, shown: [Pattern]) -> [String: NotClear] {
        let covered = Set(shown.flatMap(\.habitIDs))
        var out: [String: NotClear] = [:]
        for habit in input.journal.habits where !habit.archived && !covered.contains(habit.id) {
            let about = run.links.filter { $0.source == .habit(habit.id) || $0.target == .habit(habit.id) }
            guard let nearest = about.min(by: { a, b in
                a.failed.count != b.failed.count ? a.failed.count < b.failed.count : ranksAbove(a, b)
            }) else { continue }
            let short = LinkModel.showsFromDays - run.days
            let other = nearest.source == .habit(habit.id) ? nearest.target : nearest.source
            out[habit.id] = NotClear(habitID: habit.id, link: nearest, needs: short > 0 ? short : nil, wants: wanted(other, input))
        }
        return out
    }

    static func wanted(_ node: LinkNode, _ input: InsightsInput) -> InsightSource? {
        switch node {
        case .sleepAmount, .sleepTiming, .recovery, .movement: input.connected(.health) ? nil : .health
        case .load: input.connected(.calendar) ? nil : .calendar
        default: nil
        }
    }

    static func unavailable(_ input: InsightsInput) -> [Unavailable] {
        var out: [Unavailable] = []
        if !input.connected(.health) {
            out += [LinkNode.sleepAmount, .recovery, .movement].map { Unavailable(node: $0, source: .health, reason: .notConnected) }
        }
        if !input.connected(.calendar) { out.append(Unavailable(node: .load, source: .calendar, reason: .notConnected)) }
        return out
    }
}

// MARK: The kept report

/// The report as the phone keeps it between runs, sealed by the app. A file of another format, or one that will not
/// read, is nil: absent, never a half-read report.
public enum KeptReport {
    public static func encode(_ report: InsightsReport) -> Data? { try? JSONEncoder().encode(Kept(report)) }

    public static func decode(_ data: Data) -> InsightsReport? {
        guard let head = try? JSONDecoder().decode(Head.self, from: data), head.format == InsightsReport.currentFormat,
              let kept = try? JSONDecoder().decode(Kept.self, from: data)
        else { return nil }
        return kept.report
    }

    private struct Head: Codable { let format: Int }

    private struct Kept: Codable {
        let format: Int
        let asOf: String
        let patterns: [KeptPattern]
        let notClear: [KeptNotClear]
        let descriptions: [KeptDescription]
        let changes: [KeptChapter]
        let unavailable: [KeptUnavailable]
        let modelDays: Int

        init(_ r: InsightsReport) {
            format = r.format
            asOf = r.asOf.text
            patterns = r.patterns.map { KeptPattern(id: $0.id, isNew: $0.isNew, link: KeptLink($0.link)) }
            notClear = r.notClear.values.sorted { utf16Less($0.habitID, $1.habitID) }.map(KeptNotClear.init)
            descriptions = r.descriptions.map(KeptDescription.init)
            changes = r.changes.map(KeptChapter.init)
            unavailable = r.unavailable.map {
                KeptUnavailable(node: KeptNode.text($0.node), source: $0.source.rawValue, reason: $0.reason.rawValue)
            }
            modelDays = r.modelDays
        }

        var report: InsightsReport? {
            guard let day = DayKey(parsing: asOf) else { return nil }
            var refusals: [String: NotClear] = [:]
            for n in notClear {
                guard let made = n.value else { return nil }
                refusals[made.habitID] = made
            }
            let shown = patterns.compactMap { p in p.link.value.map { Pattern(id: p.id, link: $0, isNew: p.isNew) } }
            let described = descriptions.compactMap(\.value)
            let chapters = changes.compactMap(\.value)
            let left = unavailable.compactMap { u -> Unavailable? in
                guard let node = KeptNode.node(u.node), let source = InsightSource(rawValue: u.source),
                      let reason = Unavailable.Reason(rawValue: u.reason) else { return nil }
                return Unavailable(node: node, source: source, reason: reason)
            }
            guard shown.count == patterns.count, described.count == descriptions.count, chapters.count == changes.count,
                  left.count == unavailable.count else { return nil }
            return InsightsReport(
                asOf: day, patterns: shown, notClear: refusals, descriptions: described, changes: chapters,
                unavailable: left, modelDays: modelDays)
        }
    }

    private enum KeptNode {
        static let plain: [String: LinkNode] = [
            "sleepAmount": .sleepAmount, "sleepTiming": .sleepTiming, "recovery": .recovery, "movement": .movement,
            "training": .training, "eatingEnergy": .eatingEnergy, "eatingTiming": .eatingTiming, "caffeine": .caffeine,
            "alcohol": .alcohol, "moodPleasantness": .moodPleasantness, "moodEnergy": .moodEnergy,
            "weightTrend": .weightTrend, "load": .load, "urge": .urge, "screenTime": .screenTime,
        ]

        static func text(_ node: LinkNode) -> String {
            if case .habit(let id) = node { return "habit:\(id)" }
            return plain.first { $0.value == node }!.key
        }

        static func node(_ text: String) -> LinkNode? {
            text.hasPrefix("habit:") ? .habit(String(text.dropFirst(6))) : plain[text]
        }
    }

    private struct KeptPattern: Codable {
        let id: String
        let isNew: Bool
        let link: KeptLink
    }

    private struct KeptLink: Codable {
        let source: String
        let target: String
        let lag: String?
        let directed: Bool
        let effect: Double
        let low: Double
        let high: Double
        let falseSignRate: Double
        let grade: String?
        let failed: [String]
        let rows: Int
        let heldFixed: String
        let drawnMoods: Int
        let selfLoggedMoods: Int
        let score: Double

        init(_ l: Link) {
            source = KeptNode.text(l.source)
            target = KeptNode.text(l.target)
            lag = l.lag?.rawValue
            directed = l.directed
            effect = l.effect
            low = l.interval.lowerBound
            high = l.interval.upperBound
            falseSignRate = l.falseSignRate
            grade = l.grade?.rawValue
            failed = l.failed.map(\.rawValue)
            rows = l.rows
            heldFixed = l.heldFixed.rawValue
            drawnMoods = l.drawnMoods
            selfLoggedMoods = l.selfLoggedMoods
            score = l.score
        }

        var value: Link? {
            guard let s = KeptNode.node(source), let t = KeptNode.node(target), low <= high,
                  let held = HeldFixed(rawValue: heldFixed) else { return nil }
            let window = lag.flatMap(LagWindow.init(rawValue:))
            let checks = failed.compactMap(LinkCheck.init(rawValue:))
            guard (lag == nil) == (window == nil), checks.count == failed.count else { return nil }
            let graded = grade.flatMap(LinkGrade.init(rawValue:))
            guard (grade == nil) == (graded == nil) else { return nil }
            return Link(
                source: s, target: t, lag: window, directed: directed, effect: effect, interval: low...high,
                falseSignRate: falseSignRate, grade: graded, failed: checks, rows: rows, heldFixed: held,
                drawnMoods: drawnMoods, selfLoggedMoods: selfLoggedMoods, score: score)
        }
    }

    private struct KeptNotClear: Codable {
        let habitID: String
        let link: KeptLink
        let needs: Int?
        let wants: String?

        init(_ n: NotClear) {
            habitID = n.habitID
            link = KeptLink(n.link)
            needs = n.needs
            wants = n.wants?.rawValue
        }

        var value: NotClear? {
            guard let l = link.value else { return nil }
            let source = wants.flatMap(InsightSource.init(rawValue:))
            guard (wants == nil) == (source == nil) else { return nil }
            return NotClear(habitID: habitID, link: l, needs: needs, wants: source)
        }
    }

    private struct KeptDescription: Codable {
        let habitID: String
        let kind: String
        let sliceEntries: Int
        let entries: Int
        let text: String

        init(_ d: Description) {
            habitID = d.habitID
            switch d.kind {
            case .busiestWeekday(let w): kind = "weekday:\(w)"
            case .busiestHour(let h): kind = "hour:\(h)"
            case .triggerShare(let path): kind = "trigger:\(path)"
            case .sessionDays: kind = "sessionDays"
            case .busyEvenings: kind = "busyEvenings"
            case .withHabit(let id): kind = "withHabit:\(id)"
            case .moodWord(let word): kind = "moodWord:\(word)"
            case .mealKind(let name): kind = "mealKind:\(name)"
            }
            sliceEntries = d.sliceEntries
            entries = d.entries
            text = d.text
        }

        var value: Description? {
            let made: Description.Kind
            if kind == "sessionDays" {
                made = .sessionDays
            } else if kind == "busyEvenings" {
                made = .busyEvenings
            } else if kind.hasPrefix("weekday:"), let w = Int(kind.dropFirst(8)) {
                made = .busiestWeekday(w)
            } else if kind.hasPrefix("hour:"), let h = Int(kind.dropFirst(5)) {
                made = .busiestHour(h)
            } else if kind.hasPrefix("trigger:") {
                made = .triggerShare(String(kind.dropFirst(8)))
            } else if kind.hasPrefix("withHabit:") {
                made = .withHabit(String(kind.dropFirst(10)))
            } else if kind.hasPrefix("moodWord:") {
                made = .moodWord(String(kind.dropFirst(9)))
            } else if kind.hasPrefix("mealKind:") {
                made = .mealKind(String(kind.dropFirst(9)))
            } else {
                return nil
            }
            return Description(habitID: habitID, kind: made, sliceEntries: sliceEntries, entries: entries, text: text)
        }
    }

    private struct KeptChapter: Codable {
        let start: String
        let end: String
        let from: String?
        let to: String?
        let series: [String]
        let values: [Double]
        let sure: Bool

        init(_ c: Chapter) {
            start = c.start.text
            end = c.end.text
            from = c.startRange?.lowerBound.text
            to = c.startRange?.upperBound.text
            series = c.levels.map(\.series)
            values = c.levels.map(\.value)
            sure = c.sure
        }

        var value: Chapter? {
            guard let s = DayKey(parsing: start), let e = DayKey(parsing: end), series.count == values.count else { return nil }
            var range: ClosedRange<DayKey>?
            if let from, let to {
                guard let a = DayKey(parsing: from), let b = DayKey(parsing: to), a <= b else { return nil }
                range = a...b
            }
            let levels = zip(series, values).map { Chapter.Level(series: $0, value: $1) }
            return Chapter(start: s, end: e, startRange: range, levels: levels, sure: sure)
        }
    }

    private struct KeptUnavailable: Codable {
        let node: String
        let source: String
        let reason: String
    }
}
