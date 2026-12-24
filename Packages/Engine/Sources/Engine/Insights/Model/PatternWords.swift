import Foundation

// A pattern's card: one short plain sentence and the figures beside it. The sentence says what went with what and
// by how much, never why, and never how it was worked out.

enum PatternWords {
    /// The source's high day as a clause ("you walk more") and as a thing ("more walking").
    static func source(_ node: PatternNode, name: (String) -> String?, byAmount: Bool) -> (clause: String, thing: String) {
        switch node {
        case .sleep: return ("you sleep longer", "longer sleep")
        case .recovery: return ("your heart rate variability is higher", "higher heart rate variability")
        case .movement: return ("you walk more", "more walking")
        case .training: return ("you train harder", "harder training")
        case .eating: return ("you eat more", "eating more")
        case .caffeine: return ("you have more caffeine", "more caffeine")
        case .alcohol: return ("you have more alcohol with meals", "more alcohol with meals")
        case .pleasantness: return ("your mood is higher", "higher mood")
        case .energy: return ("you have more energy", "more energy")
        case .weight: return ("you weigh more", "weighing more")
        case .urge: return ("your urges are stronger", "stronger urges")
        case .habit(let id):
            let n = name(id) ?? "this habit"
            return byAmount ? ("you have more \(n)", "more \(n)") : ("you have \(n)", n)
        }
    }

    static func when(_ source: PatternNode, _ target: PatternNode, _ lag: PatternLag, name: (String) -> String?, byAmount: Bool) -> String {
        let s = Self.source(source, name: name, byAmount: byAmount)
        let night = target == .sleep || target == .recovery
        let isHabit = if case .habit = source { true } else { false }
        switch lag {
        case .sameDay:
            if source == .sleep { return "After nights you sleep longer" }
            if source == .recovery { return "After nights your heart rate variability is higher" }
            return isHabit && !byAmount ? "On days with \(s.thing)" : "On days \(s.clause)"
        case .dayBefore:
            if night { return isHabit ? "On nights after \(s.thing)" : "On nights after \(s.clause)" }
            // Sleep and recovery count on the day they end, so the day before's is the night before last.
            if source == .sleep { return "The second day after a longer sleep" }
            if source == .recovery { return "The second day after your heart rate variability is higher" }
            return isHabit ? "The day after \(s.thing)" : "The day after \(s.clause)"
        case .threeDays:
            return isHabit && !byAmount ? "After three days with more \(s.thing)" : "After three days of \(s.thing)"
        case .week:
            return isHabit && !byAmount ? "After a week with more \(s.thing)" : "After a week of \(s.thing)"
        }
    }

    /// What the target does, with the size where the target has a unit people use.
    static func what(_ target: PatternNode, more: Bool, amount: String?, name: (String) -> String?) -> String {
        let a = amount.map { $0 + " " } ?? ""
        switch target {
        case .sleep: return "you sleep \(a)\(more ? "longer" : "less")"
        case .recovery: return "your heart rate variability is \(a)\(more ? "higher" : "lower")"
        case .movement: return "you walk \(a)\(more ? "more" : "fewer")"
        case .training: return "your sessions feel \(a)\(more ? "harder" : "easier")"
        case .eating: return "you eat \(a)\(more ? "more" : "less")"
        case .caffeine: return "you have \(a)\(more ? "more" : "less") caffeine"
        case .alcohol: return "you have \(a)\(more ? "more" : "less") alcohol with meals"
        case .pleasantness: return "your mood is \(more ? "higher" : "lower")"
        case .energy: return "you have \(more ? "more" : "less") energy"
        case .weight: return "you weigh \(a)\(more ? "more" : "less")"
        case .urge: return "your urges are \(more ? "stronger" : "weaker")"
        case .habit(let id): return "you have \(a)\(more ? "more" : "less") \(name(id) ?? "of this habit")"
        }
    }

    /// A size as a number and the target's own unit; no unit where it is the app's own scale.
    static func number(_ target: PatternNode, _ size: Double) -> (number: String, unit: String?) {
        let v = abs(size)
        func stepped(_ step: Double) -> String {
            let r = (v / step).rounded() * step
            return step >= 1 ? String(Int(r)) : String(format: "%.1f", r)
        }
        switch target {
        case .sleep: return (String(Int(v.rounded())), "minutes")
        case .recovery: return (stepped(1), "ms")
        case .movement: return (stepped(v >= 1000 ? 100 : 10), "steps")
        case .training: return (stepped(0.5), "points")
        case .eating: return (stepped(10), "kcal")
        case .caffeine: return (stepped(5), "mg")
        case .alcohol: return (stepped(1), "g")
        case .weight: return (stepped(0.1), "kg")
        case .habit: return (stepped(0.1), nil)
        case .pleasantness, .energy: return (String(format: "%.2f", v), nil)
        case .urge: return (String(format: "%.1f", v), nil)
        }
    }

    /// The size as the sentence says it; nil where the target has no unit people use.
    static func amount(_ target: PatternNode, _ size: Double) -> String? {
        switch target {
        case .pleasantness, .energy, .urge: return nil
        case .sleep:
            let m = Int(abs(size).rounded())
            return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) minutes"
        default:
            let n = number(target, size)
            return n.unit.map { "\(n.number) \($0)" } ?? n.number
        }
    }

    static func sentence(_ source: PatternNode, _ target: PatternNode, _ lag: PatternLag, more: Bool, size: Double?, byAmount: Bool, name: (String) -> String?) -> String {
        "\(when(source, target, lag, name: name, byAmount: byAmount)), \(what(target, more: more, amount: size.flatMap { amount(target, $0) }, name: name))."
    }

    /// The figures beside the sentence: the size, its range and the days it rests on.
    static func figures(_ target: PatternNode, size: Double, range: ClosedRange<Double>, days: Int) -> String {
        let low = min(abs(range.lowerBound), abs(range.upperBound)), high = max(abs(range.lowerBound), abs(range.upperBound))
        let n = number(target, size)
        let unit = n.unit.map { " " + $0 } ?? (target == .pleasantness || target == .energy ? " on the wheel, -1 to 1" : target == .urge ? " of 5" : "")
        // Without its sign a range that reaches zero reads as one that does not.
        let reaches = range.lowerBound <= 0 && range.upperBound >= 0
        let between = reaches ? nil : "\(number(target, low).number) to \(number(target, high).number)"
        return ["\(n.number)\(unit)", between, "\(days) days"].compactMap { $0 }.joined(separator: " · ")
    }

    static func short(_ node: PatternNode, name: (String) -> String?) -> String {
        switch node {
        case .sleep: "sleep"
        case .recovery: "heart rate variability"
        case .movement: "steps"
        case .training: "training"
        case .eating: "eating"
        case .caffeine: "caffeine"
        case .alcohol: "alcohol with meals"
        case .pleasantness: "mood"
        case .energy: "energy"
        case .weight: "weight"
        case .urge: "urges"
        case .habit(let id): name(id) ?? "this habit"
        }
    }

    static func early(_ source: PatternNode, _ target: PatternNode, name: (String) -> String?) -> String {
        "Still learning: \(short(source, name: name)) and \(short(target, name: name))."
    }

    static func refusal(habit: String, _ source: PatternNode, _ target: PatternNode, stopped: PairVerdict.Stopped, days: Int, need: Int, name: (String) -> String?) -> String {
        let pair = "\(short(source, name: name)) and \(short(target, name: name))"
        let why = switch stopped {
        case .tooFewDays: "\(days) of \(need) days so far"
        case .withinNoise: "it could still be chance"
        case .tooSmall: "the difference is too small to count"
        case .rangeCrossesZero: "it may be no difference at all"
        case .oneWeekCarriesIt: "it rests on a single week"
        case .notHeldYet: "it has not held for three weeks yet"
        }
        return "Nothing clear for \(name(habit) ?? "this habit") yet. Closest: \(pair), but \(why)."
    }
}
