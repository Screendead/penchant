import Foundation
import Store

/// `Link` under a name SwiftUI's `Link` does not shadow, for app code.
public typealias PatternLink = Link

/// Every word a finding or a "not clear yet" line says, made from the link's kind and numbers (`insights-and-models.md`
/// section 1: copy is generated from each kind's definition and its gate values). Patterns, a habit's page and the
/// coach's finding block all call these, so no reader types a finding's words.
public enum PatternWords {
    /// Never in any template: each claims a cause or judges the person.
    public static let banned = ["makes", "leads to", "because", "good", "well done", "only", "too much", "careful"]

    public static let chip = "A link, not a cause"

    /// "The day after more wine, sleep is about 25 min shorter."
    public static func sentence(_ link: Link, name: (String) -> String) -> String {
        let source = noun(link.source, name: name)
        let target = noun(link.target, name: name)
        let amount = size(link.effect, of: link.target)
        let way = direction(link.effect, of: link.target)
        guard link.directed, let lag = link.lag else {
            return "\(capitalised(source)) and \(target) move together: \(target) about \(amount) \(way) on the same days."
        }
        return "\(when(lag, source)), \(target) is about \(amount) \(way)."
    }

    /// "Seen over 214 days. Somewhere from 12 to 38 min."
    public static func strength(_ link: Link) -> String {
        let low = size(min(abs(link.interval.lowerBound), abs(link.interval.upperBound)), of: link.target)
        let high = size(max(abs(link.interval.lowerBound), abs(link.interval.upperBound)), of: link.target)
        return "Seen over \(link.rows) days. Somewhere from \(low) to \(high)."
    }

    /// What was held fixed, for "Why?".
    public static func why(_ link: Link) -> String {
        switch link.heldFixed {
        case .basics:
            "Compared with your own days, with the weekday, the season, the day before and plan changes held fixed."
        case .everyNode:
            "Compared with your own days, with the weekday, the season, the day before, plan changes and yesterday's sleep, food, training and mood held fixed."
        }
    }

    /// The checks after too few days, in the order the line names the first one failed.
    public static let checkOrder: [LinkCheck] = [.falseSignRate, .interval, .weeks, .floor]

    /// "Wine and sleep came closest. Not enough days yet: 29 more." The habit first, then the fixed phrase for the
    /// check `NotClear.reason` names.
    public static func notClear(_ refusal: NotClear, name: (String) -> String) -> String {
        let habit = LinkNode.habit(refusal.habitID)
        let other = refusal.link.source == habit ? refusal.link.target : refusal.link.source
        let pair = "\(capitalised(noun(habit, name: name))) and \(noun(other, name: name)) came closest."
        if let wants = refusal.wants { return "\(pair) This needs \(sourceName(wants))." }
        return "\(pair) \(failed(refusal.reason, needs: refusal.needs))"
    }

    static func failed(_ check: LinkCheck, needs: Int?) -> String {
        switch check {
        case .days: needs.map { "Not enough days yet: \($0) more." } ?? "Not enough days with both yet."
        case .falseSignRate: "It could still be chance."
        case .interval: "The difference could be nothing."
        case .weeks: "It does not hold every week."
        case .floor: "The difference is small."
        }
    }

    public static func sourceName(_ source: InsightSource) -> String {
        switch source {
        case .health: "sleep from Apple Health"
        case .calendar: "busy times from your calendar"
        case .screenTime: "Screen Time"
        }
    }

    static func noun(_ node: LinkNode, name: (String) -> String) -> String {
        switch node {
        case .sleepAmount: "sleep"
        case .sleepTiming: "bedtime"
        case .recovery: "recovery"
        case .movement: "step count"
        case .training: "training"
        case .eatingEnergy: "calories"
        case .eatingTiming: "meal times"
        case .caffeine: "caffeine"
        case .alcohol: "alcohol"
        case .habit(let id): name(id).lowercased()
        case .moodPleasantness: "mood"
        case .moodEnergy: "energy"
        case .weightTrend: "weight"
        case .load: "busy time"
        case .screenTime: "screen time"
        case .urge: "urges"
        }
    }

    static func when(_ lag: LagWindow, _ source: String) -> String {
        switch lag {
        case .sameDay: "On days with more \(source)"
        case .previousDay: "The day after more \(source)"
        case .threeDays: "In the 3 days after more \(source)"
        case .week: "In the week after more \(source)"
        case .twoHours: "In the 2 hours after \(source)"
        case .eightHours: "In the 8 hours after \(source)"
        }
    }

    /// The effect in the target's own units, unsigned.
    static func size(_ effect: Double, of node: LinkNode) -> String {
        let x = abs(effect)
        switch node {
        case .sleepAmount, .sleepTiming, .eatingTiming, .load, .screenTime:
            let minutes = Int(x.rounded())
            return minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
        case .movement: return "\(Int((x / 100).rounded()) * 100)"
        case .eatingEnergy: return "\(Int(x.rounded())) kcal"
        case .caffeine: return "\(Int(x.rounded())) mg"
        case .alcohol: return "\(Comparison.number(x)) g"
        case .weightTrend: return "\(Comparison.number(x)) kg"
        case .moodPleasantness, .moodEnergy: return "\(Comparison.number(x * 10)) points in 10"
        case .recovery: return "\(Int(x.rounded())) ms"
        case .habit, .training, .urge: return "\(Comparison.number(x)) a day"
        }
    }

    static func direction(_ effect: Double, of node: LinkNode) -> String {
        let up = effect >= 0
        switch node {
        case .sleepAmount: return up ? "longer" : "shorter"
        case .sleepTiming, .eatingTiming: return up ? "later" : "earlier"
        default: return up ? "higher" : "lower"
        }
    }

    static func capitalised(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}
