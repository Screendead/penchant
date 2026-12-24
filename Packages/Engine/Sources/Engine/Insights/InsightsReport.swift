import Foundation
import Store

/// What the journal shows and what changed when (`insights-and-models.md` section 2): Today's strip, Patterns, a
/// habit's page and both coach tiers read this one report, and nothing else computes either.
public struct InsightsReport: Hashable, Sendable {
    /// Rises on any change to these types; a kept report of another format reads as absent.
    public static let currentFormat = 7

    public let asOf: DayKey
    public let format: Int
    /// "What your journal shows": plain counts and averages, never a cause.
    public let descriptions: [Description]
    /// What changed and when.
    public let changes: [Chapter]
    /// What goes with what, the surest first: shown findings, then pairs still being learned.
    public let patterns: [Pattern]
    /// One a habit with no finding: the pair that came closest and what stopped it.
    public let notClear: [PatternRefusal]
    /// Set while there are too few days for any pattern; then `patterns` and `notClear` are empty.
    public let learning: PatternLearning?

    public init(
        asOf: DayKey, descriptions: [Description] = [], changes: [Chapter] = [], patterns: [Pattern] = [],
        notClear: [PatternRefusal] = [], learning: PatternLearning? = nil
    ) {
        self.asOf = asOf
        self.format = Self.currentFormat
        self.descriptions = descriptions
        self.changes = changes
        self.patterns = patterns
        self.notClear = notClear
        self.learning = learning
    }

    public func descriptions(for habitID: String) -> [Description] { descriptions.filter { $0.habitID == habitID } }
}

public enum InsightsEngine {
    /// The whole report. Runs off the main actor, never on a page opening.
    public static func report(_ input: InsightsInput) -> InsightsReport {
        let found = Patterns.find(input)
        return InsightsReport(
            asOf: input.today, descriptions: input.descriptions(), changes: Chapters.find(input), patterns: found.patterns,
            notClear: found.notClear, learning: found.learning)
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
        let descriptions: [KeptDescription]
        let changes: [KeptChapter]
        let patterns: [KeptPattern]
        let notClear: [KeptRefusal]
        let learning: PatternLearning?

        init(_ r: InsightsReport) {
            patterns = r.patterns.map(KeptPattern.init)
            notClear = r.notClear.map(KeptRefusal.init)
            learning = r.learning
            format = r.format
            asOf = r.asOf.text
            descriptions = r.descriptions.map(KeptDescription.init)
            changes = r.changes.map(KeptChapter.init)
        }

        var report: InsightsReport? {
            guard let day = DayKey(parsing: asOf) else { return nil }
            let described = descriptions.compactMap(\.value)
            let chapters = changes.compactMap(\.value)
            let found = patterns.compactMap(\.value), refused = notClear.compactMap(\.value)
            guard described.count == descriptions.count, chapters.count == changes.count, found.count == patterns.count,
                  refused.count == notClear.count
            else { return nil }
            return InsightsReport(asOf: day, descriptions: described, changes: chapters, patterns: found, notClear: refused, learning: learning)
        }
    }

    private struct KeptDescription: Codable {
        let habitID: String
        let kind: String
        let sliceEntries: Int
        let entries: Int
        let text: String
        let drawn: Description.Drawn?

        init(_ d: Description) {
            habitID = d.habitID
            switch d.kind {
            case .weekdays(let days): kind = "weekdays:\(days.map(String.init).joined(separator: ","))"
            case .hours(let from): kind = "hours:\(from)"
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
            drawn = d.drawn
        }

        var value: Description? {
            let made: Description.Kind
            if kind == "sessionDays" {
                made = .sessionDays
            } else if kind == "busyEvenings" {
                made = .busyEvenings
            } else if kind.hasPrefix("weekdays:") {
                made = .weekdays(kind.dropFirst(9).split(separator: ",").compactMap { Int($0) })
            } else if kind.hasPrefix("hours:"), let h = Int(kind.dropFirst(6)) {
                made = .hours(from: h)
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
            return Description(habitID: habitID, kind: made, sliceEntries: sliceEntries, entries: entries, text: text, drawn: drawn)
        }
    }

    private struct KeptPattern: Codable {
        let source: String
        let target: String
        let lag: String
        let more: Bool
        let size: Double?
        let low: Double?
        let high: Double?
        let days: Int
        let grade: String
        let text: String
        let figures: String?

        init(_ p: Pattern) {
            source = p.source.key
            target = p.target.key
            lag = p.lag.rawValue
            more = p.more
            size = p.size
            low = p.range?.lowerBound
            high = p.range?.upperBound
            days = p.days
            grade = p.grade.rawValue
            text = p.text
            figures = p.figures
        }

        var value: Pattern? {
            guard let s = PatternNode(key: source), let t = PatternNode(key: target), let l = PatternLag(rawValue: lag),
                  let g = Pattern.Grade(rawValue: grade)
            else { return nil }
            var range: ClosedRange<Double>?
            if let low, let high {
                guard low <= high else { return nil }
                range = low...high
            }
            return Pattern(source: s, target: t, lag: l, more: more, size: size, range: range, days: days, grade: g, text: text, figures: figures)
        }
    }

    private struct KeptRefusal: Codable {
        let habitID: String
        let source: String
        let target: String
        let lag: String
        let stopped: String
        let text: String

        init(_ r: PatternRefusal) {
            habitID = r.habitID
            source = r.source.key
            target = r.target.key
            lag = r.lag.rawValue
            stopped = r.stopped.rawValue
            text = r.text
        }

        var value: PatternRefusal? {
            guard let s = PatternNode(key: source), let t = PatternNode(key: target), let l = PatternLag(rawValue: lag),
                  let why = PatternRefusal.Stopped(rawValue: stopped)
            else { return nil }
            return PatternRefusal(habitID: habitID, source: s, target: t, lag: l, stopped: why, text: text)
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
}
