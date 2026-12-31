import Actions
import Foundation
import Store

/// The one place that says which saved food some words name and how much of it they say. Whatever read the words, a model
/// included, a food that is saved is logged with its own figures and, unless a size is said, its own serving.
struct SavedFoods {
    let foods: [CoachState.Food]

    /// In the order kept, so the newest is last.
    init(_ foods: [CoachState.Food]) { self.foods = foods }

    // MARK: Which

    /// The food `name` names: exactly, else by its words, its brand said or not. Nil when none does, or more than one.
    func named(_ name: String) -> CoachState.Food? { Self.named(name, foods.map(Own.init)) }

    private static func named(_ name: String, _ own: [Own]) -> CoachState.Food? {
        let key = FoodMatcher.key(name)
        if !key.isEmpty, let exact = own.last(where: { $0.keys.contains(key) }) { return exact.food }
        let said = Set(tokens(name))
        let hits = said.isEmpty ? [] : own.filter { $0.isNamed(by: said) }
        return hits.count == 1 ? hits[0].food : nil
    }

    /// A food with its name read. Reading one takes long enough that doing it for every run of words heard froze the app.
    private struct Own {
        let food: CoachState.Food
        let keys: Set<String>
        /// The most words it is looked for in.
        let most: Int
        private let all: Set<String>, enough: [Set<String>]

        /// Enough to name it: every word that tells it from others. The brand may be left out, and so may the first word of a
        /// name kept with no brand ("Zorba Quill Mango" is a quill mango).
        init(_ food: CoachState.Food) {
            self.food = food
            keys = [FoodMatcher.key(food.name), FoodMatcher.key("\(food.brand ?? "") \(food.name)")]
            let name = tokens(food.name), brand = tokens(food.brand ?? ""), apart = Set(name).subtracting(brand)
            most = name.count + brand.count + 3
            all = Set(name + brand)
            enough = [apart.isEmpty ? Set(name) : apart] + (food.brand == nil && name.count >= 3 ? [Set(name.dropFirst())] : [])
        }

        func isNamed(by said: Set<String>) -> Bool { said.isSubset(of: all) && enough.contains { $0.isSubset(of: said) } }
    }

    /// Where in the words each saved food is named, in the order kept: the longest run of them that names it.
    private func places(in heard: [String]) -> [Range<Int>?] {
        let own = foods.map(Own.init), names = heard.map { !Self.tokens($0).isEmpty }
        var out = [Range<Int>?](repeating: nil, count: own.count)
        for length in stride(from: min(own.map(\.most).max() ?? 0, heard.count), through: 1, by: -1) {
            for start in 0...(heard.count - length) {
                let run = start..<(start + length)
                // "ml of a quill mango": what sizes it stays outside its name.
                guard names[run.lowerBound], names[run.upperBound - 1], Self.quantity(heard[run.lowerBound]) == nil,
                    let food = Self.named(heard[run].joined(separator: " "), own)
                else { continue }
                for i in own.indices where out[i] == nil && length <= own[i].most && foods[i].name == food.name { out[i] = run }
            }
        }
        return out
    }

    /// The saved foods the words name, each once.
    func said(in heard: String) -> [CoachState.Food] {
        zip(foods, places(in: Self.words(heard))).compactMap { $1 == nil ? nil : $0 }
    }

    // MARK: How much

    /// One of `food`, in its own unit: its serving, else what counts as one, else a drink's whole pack.
    static func one(_ food: CoachState.Food) -> Double? {
        food.serving ?? (food.counts?.habits.isEmpty == false ? food.counts?.size : nil) ?? (food.unit == .ml ? food.pack : nil)
    }

    /// How much of `food` was had, in its own unit: what the words say, else one. `guess`, a model's amount, stands only
    /// where the words size it with no figure ("most of it", "a big bowl"), agree with it without naming the food, or where
    /// the food has no size of its own.
    func amount(of food: CoachState.Food, heard: String, guess: (amount: Double, unit: String)?) -> Double? {
        let given = guess.flatMap { g in AmountUnit(rawValue: g.unit).flatMap { food.amountOf(g.amount, $0) } }
        let words = Self.words(heard), one = Self.one(food)
        guard let i = foods.lastIndex(of: food), let at = places(in: words)[i] else {
            let vague = words.contains { Self.vague.contains($0) || Self.little.contains($0) }
            return given.map { vague || one == nil || Self.could($0, food, words) ? $0 : one! } ?? one
        }
        // What stands beside its name, up to where another thing begins.
        let before = words[..<at.lowerBound].reversed().prefix { !Self.breaks.contains($0) }.reversed()
        let after = words[at.upperBound...].drop { $0 == "," }.prefix { !Self.breaks.contains($0) }
        let near = Array(before) + ["|"] + Array(after)
        let said = Self.figures(near, food)
        if let measured = said.measured { return measured * (said.count ?? 1) }
        if near.contains(where: Self.little.contains) || said.count == nil && near.contains(where: Self.vague.contains) { return given ?? one }
        let each = near.contains(where: Self.containers.contains) ? food.pack ?? one : one
        return each.map { $0 * (said.count ?? 1) } ?? given
    }

    /// Whether the words, which do not name the food, give this much of it: a measure said, or so many servings or packs.
    private static func could(_ given: Double, _ food: CoachState.Food, _ words: [String]) -> Bool {
        let near = { (a: Double, b: Double) in abs(a - b) <= 0.02 * b }
        var counts = [1.0], measured: [Double] = []
        for (i, word) in words.enumerated() {
            guard let n = quantity(word) else { continue }
            let next = i + 1 < words.count ? words[i + 1] : ""
            if let (unit, times) = measures[next] { if unit == food.unit { measured.append(n * times) } } else { counts.append(n) }
        }
        let sizes = [one(food), words.contains(where: containers.contains) ? food.pack : nil].compactMap(\.self)
        return measured.contains { m in counts.contains { near(given, m * $0) } } || sizes.contains { size in counts.contains { near(given, size * $0) } }
    }

    /// The count and the measure said, each nil when it is not. A time of day is neither.
    private static func figures(_ near: [String], _ food: CoachState.Food) -> (count: Double?, measured: Double?) {
        var count: Double?, measured: Double?
        for (i, word) in near.enumerated() {
            guard let n = quantity(word) else { continue }
            let next = i + 1 < near.count ? near[i + 1] : ""
            if let (unit, times) = measures[next] {
                if unit == food.unit, !food.weightless { measured = (measured ?? 0) + n * times }
            } else if i > 0 && beforeATime.contains(near[i - 1]) || afterATime.contains(next) {
                continue
            } else if n <= 20 {
                // "half a can", "two and a half", "3 x 250 ml".
                count = n < 1 ? (count.map { $0 >= 1 ? $0 + n : $0 * n } ?? n) : (count ?? 1) * n
            }
        }
        return (count, measured)
    }

    // MARK: Words

    /// Built once: a pattern takes far longer to build than to use.
    private static let rewrites: [(NSRegularExpression, String)] = [
        (#"\band an? half\b"#, " half "), (#"\bthree[ -]quarters?\b|\b3/4\b"#, " 0.75 "), (#"\btwo[ -]thirds?\b|\b2/3\b"#, " 0.667 "),
        (#"\b1/2\b"#, " half "), (#"\b1/4\b"#, " quarter "), (#"\b1/3\b"#, " third "), (#"(\d),(\d{3})\b"#, "$1$2"),
        (#"(\d),(\d)"#, "$1.$2"), (#"(\d)\s*(ml|cl|l|g|kg|am|pm|x)\b"#, "$1 $2"), (#"\b(\d{1,2}):(\d\d)\b"#, " at $1 "), (#"[;,\n]|\.(?!\d)"#, " , "),
    ].map { (try! NSRegularExpression(pattern: $0), $1) }

    /// Lower case, each number apart from its unit ("330ml" is two words), "and a half" as one half more.
    static func words(_ text: String) -> [String] {
        var s = text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
        for (from, to) in [("½", " half "), ("¼", " quarter "), ("¾", " 0.75 "), ("⅓", " third "), ("⅔", " 0.667 ")] { s = s.replacingOccurrences(of: from, with: to) }
        for (pattern, to) in rewrites { s = pattern.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: to) }
        return s.split { !$0.isLetter && !$0.isNumber && $0 != "." && $0 != "," }.map(String.init)
    }

    /// The words that tell one food from another.
    static func tokens(_ name: String) -> [String] {
        words(name).filter { !filler.contains($0) && !containers.contains($0) && measures[$0] == nil && $0 != "," }.map(FoodMatcher.key).filter { !$0.isEmpty }
    }

    private static func quantity(_ word: String) -> Double? { counts[word] ?? Double(word).flatMap { $0 > 0 && $0.isFinite ? $0 : nil } }

    private static let counts: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "couple": 2, "few": 3, "half": 0.5, "third": 1.0 / 3, "quarter": 0.25,
    ]
    private static let measures: [String: (CoachState.FoodUnit, Double)] = [
        "ml": (.ml, 1), "mls": (.ml, 1), "millilitres": (.ml, 1), "cl": (.ml, 10), "l": (.ml, 1000), "litre": (.ml, 1000), "litres": (.ml, 1000),
        "pint": (.ml, 568), "pints": (.ml, 568), "g": (.g, 1), "grams": (.g, 1), "gram": (.g, 1), "kg": (.g, 1000),
    ]
    private static let filler: Set<String> = [
        "a", "an", "the", "of", "my", "some", "drink", "energy", "flavour", "flavor", "flavoured", "from", "x",
    ]
    private static let containers: Set<String> = [
        "can", "cans", "tin", "tins", "bottle", "bottles", "pack", "packs", "packet", "packets", "carton", "cartons", "pouch", "whole", "entire",
    ]
    private static let vague: Set<String> = [
        "most", "rest", "large", "small", "big", "little", "double", "single", "glass", "glasses", "mug", "bowl", "bowls",
        "handful", "scoop", "scoops", "slice", "slices", "spoon", "spoons", "spoonful", "tbsp", "tsp", "oz", "cup", "cups", "square", "squares",
        "nearly", "almost", "share", "shared", "plate", "portion", "portions", "piece", "pieces",
    ]
    private static let little: Set<String> = ["bit", "bits", "sip", "sips", "bite", "bites", "mouthful", "mouthfuls", "taste", "splash", "dash"]
    private static let breaks: Set<String> = ["and", "with", "plus", "then", "also", ",", "after", "before", "but"]
    private static let beforeATime: Set<String> = ["at", "around", "by", "since", "until", "from", "about"]
    private static let afterATime: Set<String> = [
        "am", "pm", "o", "hour", "hours", "minute", "minutes", "min", "mins", "day", "days", "week", "weeks", "ago", "oclock",
    ]
}

extension SavedFoods {
    /// `item` as `food`: its name, its figures for `amount`, and what it counts as.
    static func item(_ food: CoachState.Food, amount: Double, was item: MealItemInput? = nil) -> MealItemInput {
        let portions = food.weightless ? food.serving.map { amount / $0 } : nil
        let counts: [MealCountInput]? =
            if let counted = food.counts {
                counted.habits.map { h in
                    let said = item?.counts?.first { $0.habitId == h.habit }
                    return MealCountInput(habitId: h.habit, quantity: max(0.01, (h.amount * amount / counted.size * 100).rounded() / 100), tags: said?.tags, note: said?.note)
                }
            } else { item?.counts }
        return MealItemInput(
            name: food.name, amount: Nutrients.figure(portions ?? amount), unit: portions == nil ? food.unit.rawValue : "serving",
            est: food.source == .estimate,
            nutrients: Dictionary(uniqueKeysWithValues: food.per100.scaled(amount / 100).values.map { ($0.key.rawValue, $0.value) }), food: true,
            counts: counts)
    }

    static func size(_ item: MealItemInput, of food: CoachState.Food) -> Double? {
        AmountUnit(rawValue: item.unit).flatMap { food.amountOf(item.amount, $0) }
    }

    /// Something had before, had again: a food that is saved has the figures it is kept with now, whatever that meal said.
    func again(_ item: MealItemInput) -> MealItemInput {
        guard let food = foods.last(where: { FoodMatcher.same($0.name, item.name) }) else { return item }
        guard let amount = item.est == true && item.food != true ? Self.one(food) : Self.size(item, of: food) ?? Self.one(food) else { return item }
        return Self.item(food, amount: amount, was: item)
    }

    /// Whether settling moved a figure the reply may have spoken of.
    func moved(_ before: [MealItemInput], _ after: [MealItemInput]) -> Bool {
        zip(before, after).contains { b, a in
            guard a.food == true, let food = foods.last(where: { $0.name == a.name }), let size = Self.size(b, of: food), let now = Self.size(a, of: food)
            else { return a.food == true }
            return b.nutrients?.isEmpty == false || abs(size - now) > 0.02 * now
        }
    }

    /// The meals of one reply with every item that is a saved food made that food. A saved food the words name, that no item
    /// was given as, is the one item sharing a word with it, or the only one there is. `was`: what a corrected meal held, whose
    /// amounts stand where the words say nothing of them.
    func settle(_ meals: [[MealItemInput]], heard: String, was: [MealItem] = []) -> [[MealItemInput]] {
        var found = meals.map { $0.map { named($0.name) } }
        var left = said(in: heard).filter { f in !found.joined().contains { $0?.name == f.name } }
        let loose = meals.indices.flatMap { m in meals[m].indices.filter { found[m][$0] == nil }.map { (m, $0) } }
        for (m, i) in loose {
            let own = Set(Self.tokens(meals[m][i].name))
            // Named with a word more than the food has, it is another of its kind ("Quill Mango Zero").
            left.removeAll { own.isStrictSuperset(of: Self.tokens($0.name)) }
            let at = left.firstIndex { !own.isDisjoint(with: Self.tokens($0.name) + Self.tokens($0.brand ?? "")) }
                ?? (loose.count == 1 && meals.joined().count == 1 && left.count == 1 ? 0 : nil)
            if let at { found[m][i] = left.remove(at: at) }
        }
        return meals.indices.map { m in
            meals[m].indices.map { i in
                var item = meals[m][i]
                guard let food = found[m][i] else {
                    item.food = nil
                    return item
                }
                let had = was.first { FoodMatcher.same($0.name, food.name) }.flatMap { food.amountOf($0.amount, $0.unit) }
                if let had, let given = Self.size(item, of: food), abs(given - had) <= 0.02 * had { return Self.item(food, amount: had, was: item) }
                guard let amount = amount(of: food, heard: heard, guess: (item.amount, item.unit)) else {
                    item.food = nil
                    return item
                }
                return Self.item(food, amount: amount, was: item)
            }
        }
    }
}
