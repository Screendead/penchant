import Foundation
import Store

/// One thing that goes with another in the person's own days (docs/design/mood/stage-3.md section 5).
public struct Pattern: Hashable, Sendable {
    public enum Grade: String, Hashable, Sendable {
        /// The person's own experiment confirmed it. Nothing grades a pattern so yet.
        case tested
        /// Shown as a finding.
        case consistent
        /// Leaning, not a finding: shown as still learning, with no size.
        case early
    }

    public let source: PatternNode
    public let target: PatternNode
    public let lag: PatternLag
    /// Whether more of the source goes with more of the target.
    public let more: Bool
    /// The difference between a high day and a low day of the source, in the target's own units (sleep in minutes,
    /// heart rate variability in milliseconds, weight in kilograms, a habit in its own measure); nil while early.
    public let size: Double?
    public let range: ClosedRange<Double>?
    /// The days it rests on.
    public let days: Int
    public let grade: Grade
    /// The card's sentence, and the figures beside it; no figures while early.
    public let text: String
    public let figures: String?
}

/// Why a habit has no pattern: the pair that came closest and what stopped it.
public struct PatternRefusal: Hashable, Sendable {
    public typealias Stopped = PairVerdict.Stopped

    public let habitID: String
    public let source: PatternNode
    public let target: PatternNode
    public let lag: PatternLag
    public let stopped: Stopped
    public let text: String
}

/// Too few days for any pattern.
public struct PatternLearning: Hashable, Sendable, Codable {
    public let days: Int
    /// The days the first patterns need.
    public let needs: Int
    public let text: String
}

public enum Patterns {
    /// The most pairs shown as still learning.
    static let earlyShown = 3
    /// A pair is still learning when its sign is this likely to be right at least.
    static let earlyLine = 0.5

    public static func find(_ input: InsightsInput, settings: PatternSettings = PatternSettings()) -> (patterns: [Pattern], notClear: [PatternRefusal], learning: PatternLearning?) {
        let result = PatternModel.run(input, settings: settings)
        let name: (String) -> String? = { input.habitNames[$0] }
        if result.days < settings.fittingDays {
            let text = "Learning how your days go together. \(max(0, result.days)) of \(settings.findingDays) days."
            return ([], [], PatternLearning(days: max(0, result.days), needs: settings.findingDays, text: text))
        }
        func size(_ v: PairVerdict) -> (size: Double, range: ClosedRange<Double>?) {
            // Recovery is kept in its own spread; a person reads it as heart rate variability.
            let scale = v.best.target == .recovery ? result.recoveryMilliseconds ?? 1 : 1
            return (v.size * scale, v.range.map { ($0.lowerBound * scale)...($0.upperBound * scale) })
        }
        var patterns: [Pattern] = []
        for v in result.verdicts.filter(\.shown).sorted(by: { $0.falseSign < $1.falseSign }) {
            let s = size(v)
            guard let range = s.range else { continue }
            patterns.append(Pattern(
                source: v.best.source, target: v.best.target, lag: v.best.lag, more: v.size > 0, size: s.size, range: range,
                days: v.best.rows, grade: .consistent,
                text: PatternWords.sentence(v.best.source, v.best.target, v.best.lag, more: v.size > 0, size: s.size, byAmount: v.low != 0, name: name),
                figures: PatternWords.figures(v.best.target, size: s.size, range: range, days: v.best.rows)))
        }
        let leaning = result.verdicts.filter { !$0.shown && $0.falseSign <= earlyLine }.sorted { $0.falseSign < $1.falseSign }
        for v in leaning.prefix(earlyShown) {
            patterns.append(Pattern(
                source: v.best.source, target: v.best.target, lag: v.best.lag, more: v.size > 0, size: nil, range: nil, days: v.best.rows,
                grade: .early, text: PatternWords.early(v.best.source, v.best.target, name: name), figures: nil))
        }
        var notClear: [PatternRefusal] = []
        for habit in input.journal.habits where !habit.archived {
            let node = PatternNode.habit(habit.id)
            let own = result.verdicts.filter { $0.best.source == node || $0.best.target == node }
            guard !own.contains(where: \.shown), let closest = own.min(by: { $0.falseSign < $1.falseSign }), let stopped = closest.stopped else { continue }
            notClear.append(PatternRefusal(
                habitID: habit.id, source: closest.best.source, target: closest.best.target, lag: closest.best.lag, stopped: stopped,
                text: PatternWords.refusal(habit: habit.id, closest.best.source, closest.best.target, stopped: stopped, days: result.days, need: settings.findingDays, name: name)))
        }
        return (patterns, notClear, nil)
    }
}

extension Patterns {
    /// Every kind of source against every kind of target, as the card says it: the sentences to read through.
    public static func sentenceTable() -> String {
        let name: (String) -> String? = { $0 == "a" ? "Wine" : "Coffee" }
        let sources: [(PatternNode, Bool)] = [
            (.habit("a"), false), (.habit("b"), true), (.sleep, true), (.recovery, true), (.movement, true), (.training, true), (.eating, true),
            (.caffeine, true), (.alcohol, true), (.pleasantness, true), (.energy, true), (.weight, true), (.urge, true),
        ]
        let targets: [(PatternNode, Double)] = [
            (.sleep, -25), (.recovery, -4), (.movement, 900), (.training, 1.5), (.eating, 180), (.caffeine, -40), (.alcohol, 6), (.pleasantness, -0.1),
            (.energy, 0.1), (.weight, 0.3), (.habit("a"), 0.6),
        ]
        var out = "| Source | Target | Same day | Day before |\n| --- | --- | --- | --- |\n"
        for (s, byAmount) in sources {
            for (t, size) in targets where s != t {
                func say(_ lag: PatternLag) -> String { PatternWords.sentence(s, t, lag, more: size > 0, size: size, byAmount: byAmount, name: name) }
                let label = PatternWords.short(s, name: name) + (s == .habit("a") ? " (some days)" : s == .habit("b") ? " (every day)" : "")
                out += "| \(label) | \(PatternWords.short(t, name: name)) | \(say(.sameDay)) | \(say(.dayBefore)) |\n"
            }
        }
        out += "\n| Source | Three days | A week |\n| --- | --- | --- |\n"
        for (s, byAmount) in sources {
            func say(_ lag: PatternLag) -> String { PatternWords.sentence(s, .eating, lag, more: true, size: 180, byAmount: byAmount, name: name) }
            out += "| \(PatternWords.short(s, name: name)) | \(say(.threeDays)) | \(say(.week)) |\n"
        }
        return out
    }
}
