import Actions
import Foundation
import Store

/// A typed meal line, cut into one meal per time named, each matched on the phone against saved foods and recent
/// meals. It never guesses a figure: an item that matches nothing, or more than one thing, leaves its meal's figures
/// not known.
struct FoodMatcher {
    /// A typed meal before it is saved.
    struct Draft: Equatable, Identifiable {
        var id: Int
        var text: String
        /// `HH:mm`; nil when no time was said.
        var time: String?
        /// Empty when any item did not match.
        var items: [MealItemInput]
        var unmatched: [String]
    }

    /// One thing that can be matched by name: a saved food (figures per 100 g or ml, and its serving), or an item
    /// from a recent meal (figures for its amount).
    struct Known {
        var name: String
        var unit: String
        var amount: Double
        var nutrients: [String: Double]
        var saved: Bool
        /// Its figures are an estimate, not a label's.
        var est = true
        /// The saved food itself, whose amounts come from its own figures.
        var food: CoachState.Food? = nil

        /// `count` of it.
        func item(_ count: Double) -> MealItemInput {
            if let food { return SavedFoods.item(food, amount: amount * count) }
            return MealItemInput(
                name: name, amount: Nutrients.figure(amount * count), unit: unit, est: est, nutrients: nutrients.mapValues { Nutrients.figure($0 * count) },
                food: saved ? true : nil)
        }
    }

    var known: [Known]
    private var saved = SavedFoods([])

    /// `had`: how much of a food with no size of its own goes in, in its unit.
    init(foods: [CoachState.Food], meals: [Meal], had: (CoachState.Food) -> Double = { $0.pack ?? 100 }) {
        var out: [Known] = []
        for f in foods {
            let one = SavedFoods.one(f) ?? had(f)
            out.append(Known(
                name: f.name, unit: f.unit.rawValue, amount: one,
                nutrients: Dictionary(uniqueKeysWithValues: f.per100.scaled(one / 100).values.map { ($0.key.rawValue, $0.value) }), saved: true, food: f))
        }
        for m in meals.reversed() {
            for i in m.items where !i.nutrients.values.isEmpty && !out.contains(where: { Self.same($0.name, i.name) }) {
                out.append(Known(
                    name: i.name, unit: i.unit.rawValue, amount: i.amount,
                    nutrients: Dictionary(uniqueKeysWithValues: i.nutrients.values.map { ($0.key.rawValue, $0.value) }),
                    saved: i.saved, est: i.est))
            }
        }
        known = out
        saved = SavedFoods(foods)
    }

    init(known: [Known]) { self.known = known }

    /// "porridge at 8, soup at 1, curry at 7" is three meals at 08:00, 13:00 and 19:00.
    func drafts(_ line: String, usual: [String: String] = [:]) -> [Draft] {
        Self.split(line, usual: usual).enumerated().map { n, part in
            let (items, unmatched) = match(part.text)
            return Draft(id: n, text: part.text, time: part.time, items: unmatched.isEmpty ? items : [], unmatched: unmatched)
        }
    }

    // MARK: Splitting by time

    static let mealTimes = ["breakfast": "08:00", "brunch": "11:00", "lunch": "13:00", "dinner": "19:00", "supper": "19:00"]

    /// Each part closes at the first time it names; parts with no time join the next one with a time, and any
    /// left at the end join the last meal. A bare hour is read forward through the day: never earlier than the one
    /// before it, and 1 to 5 is the afternoon.
    static func split(_ line: String, usual: [String: String] = [:]) -> [(text: String, time: String?)] {
        let parts = line.split(whereSeparator: { ",;\n".contains($0) })
            .flatMap { $0.components(separatedBy: " then ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var out: [(text: String, time: String?)] = []
        var pending: [String] = []
        var last: Int?
        for part in parts {
            let (rest, minutes) = time(in: part, after: last, usual: usual)
            pending.append(rest)
            if let minutes {
                last = minutes
                out.append((tidy(pending.joined(separator: ", ")), String(format: "%02d:%02d", minutes / 60, minutes % 60)))
                pending = []
            }
        }
        if !pending.isEmpty {
            let rest = tidy(pending.joined(separator: ", "))
            if let tail = out.popLast() {
                out.append((tidy(tail.text + ", " + rest), tail.time))
            } else {
                out.append((rest, nil))
            }
        }
        return out.filter { !$0.text.isEmpty }
    }

    private static let clock = try! NSRegularExpression(
        pattern: #"\b(?:at|@|around|about)?\s*([01]?\d|2[0-3])(?:[:.]([0-5]\d))?\s*(am|pm)?\b"#, options: .caseInsensitive)
    private static let mealWord = try! NSRegularExpression(
        pattern: #"\b(?:for\s+|at\s+)?(breakfast|brunch|lunch|dinner|supper)\b"#, options: .caseInsensitive)

    /// The part without its time words, and the time as minutes past midnight.
    static func time(in part: String, after last: Int?, usual: [String: String]) -> (String, Int?) {
        let ns = part as NSString
        if let m = mealWord.firstMatch(in: part, range: NSRange(location: 0, length: ns.length)) {
            let word = ns.substring(with: m.range(at: 1)).lowercased()
            if let hm = usual[word] ?? mealTimes[word], let minutes = minutes(hm) {
                return (ns.replacingCharacters(in: m.range, with: ""), minutes)
            }
        }
        for m in clock.matches(in: part, range: NSRange(location: 0, length: ns.length)).reversed() {
            let whole = ns.substring(with: m.range).lowercased()
            let said = whole.contains("at") || whole.contains("@") || whole.contains("around") || whole.contains("about")
            let hasMinutes = m.range(at: 2).location != NSNotFound
            let meridiem = m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)).lowercased() : nil
            // "2 coffees" is a count, not a time.
            guard said || hasMinutes || meridiem != nil else { continue }
            var hour = Int(ns.substring(with: m.range(at: 1))) ?? 0
            let minute = hasMinutes ? Int(ns.substring(with: m.range(at: 2))) ?? 0 : 0
            if meridiem == "pm", hour < 12 { hour += 12 }
            if meridiem == "am", hour == 12 { hour = 0 }
            if meridiem == nil, hour < 12 {
                if let last, hour * 60 + minute < last { hour += 12 } else if last == nil, (1...5).contains(hour) { hour += 12 }
            }
            guard hour < 24 else { continue }
            return (ns.replacingCharacters(in: m.range, with: ""), hour * 60 + minute)
        }
        return (part, nil)
    }

    static func minutes(_ hm: String) -> Int? {
        let p = hm.split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : nil
    }

    static func tidy(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",.")))
        if let f = t.first { t = f.uppercased() + t.dropFirst() }
        return t
    }

    // MARK: Matching

    private static let counts: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "half": 0.5, "a half": 0.5,
    ]

    /// The items that matched, and the words that did not.
    func match(_ text: String) -> ([MealItemInput], [String]) {
        let pieces = text.lowercased()
            .replacingOccurrences(of: #"\b(and|with|plus)\b|&|\+"#, with: ",", options: .regularExpression)
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            .flatMap(onSplit)
        var items: [MealItemInput] = []
        var unmatched: [String] = []
        for piece in pieces {
            guard let (count, k) = resolve(piece) else {
                unmatched.append(piece)
                continue
            }
            items.append(k.item(count))
        }
        return (items, unmatched)
    }

    /// "two eggs on toast" is two foods, but a known name with "on" in it ("beans on toast") stays one: each run of
    /// words between the "on"s takes the longest stretch that names one known thing.
    func onSplit(_ piece: String) -> [String] {
        let parts = piece.split(separator: " ").split(separator: "on").map { $0.joined(separator: " ") }
        guard parts.count > 1, resolve(piece) == nil else { return [piece] }
        var out: [String] = []
        var i = 0
        while i < parts.count {
            let end = (i..<parts.count).reversed().first { resolve(parts[i...$0].joined(separator: " on ")) != nil } ?? i
            out.append(parts[i...end].joined(separator: " on "))
            i = end + 1
        }
        return out
    }

    /// The count said and the one known thing the rest names; nil for none, or more than one.
    func resolve(_ piece: String) -> (Double, Known)? {
        var words = piece.split(separator: " ").map(String.init)
        var count = 1.0
        if let first = words.first, let n = Self.counts[first] ?? Double(first.replacingOccurrences(of: ",", with: ".")) {
            count = n
            words.removeFirst()
        }
        if words.first == "of" { words.removeFirst() }
        let name = words.joined(separator: " ")
        var hits = known.filter { Self.same($0.name, name) }
        // Its brand left out, or the word "can" with it, a saved food is still the one meant.
        if hits.isEmpty, let food = saved.named(name) { hits = known.filter { $0.food?.name == food.name } }
        guard hits.count == 1, let k = hits.first, count > 0, count <= 20 else { return nil }
        return (count, k)
    }

    /// Case, spaces and a plural "s" aside, the same name.
    static func same(_ a: String, _ b: String) -> Bool { key(a) == key(b) && !key(a).isEmpty }

    static func key(_ s: String) -> String {
        var k = s.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }
            .split(separator: " ").joined(separator: " ")
        if k.hasSuffix("ies") { k = String(k.dropLast(3)) + "y" } else if k.hasSuffix("es"), k.count > 4,
            ["ches", "shes", "xes", "sses", "oes"].contains(where: { k.hasSuffix($0) })
        {
            k = String(k.dropLast(2))
        } else if k.hasSuffix("s"), !k.hasSuffix("ss"), k.count > 3 { k = String(k.dropLast()) }
        return k
    }
}
