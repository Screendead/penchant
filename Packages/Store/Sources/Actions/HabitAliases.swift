import Foundation
import Store

/// Other names for common habits, British and American, on the phone (no Claude). Each list stays under
/// `Limits.maxAliases` so a correction from the review card still fits. Keys and names are lower case.
public enum BuiltInAliases {
    static let lists: [(names: [String], aliases: [String])] = [
        (["coffee", "coffees"], ["flat white", "latte", "espresso", "americano", "cappuccino", "cortado", "mocha", "macchiato"]),
        (["tea", "teas"], ["cuppa", "builder's tea", "green tea", "chai"]),
        (["energy drink", "energy drinks"], ["red bull", "monster", "relentless", "rockstar"]),
        (["caffeine"], ["coffee", "tea", "espresso", "energy drink"]),
        (["cigarettes", "cigarette", "smoking", "cigs"], ["cig", "cigs", "smokes", "fags", "ciggies", "rollies", "roll-ups"]),
        (["vape", "vapes", "vaping", "e-cigarette"], ["vapes", "puffs", "e-cig", "elf bar", "juul"]),
        (["nicotine pouches", "pouches", "snus"], ["pouch", "zyn", "velo", "snus"]),
        (["wine"], ["vino", "glass of red", "glass of white", "rosé", "prosecco", "fizz"]),
        (["beer", "beers"], ["pint", "pints", "lager", "ale", "bitter", "ipa", "stout", "brewski"]),
        (["cider"], ["pint of cider", "scrumpy"]),
        (["spirits", "liquor"], ["shot", "shots", "vodka", "gin", "whisky", "whiskey", "rum", "tequila"]),
        (["alcohol", "drinks", "drinking", "booze"], ["drink", "booze", "bevvy", "bevvies", "pint", "glass of wine"]),
        (["cannabis", "weed", "marijuana"], ["weed", "joint", "spliff", "blunt", "bong", "edible", "edibles"]),
        (["sweets", "candy"], ["sweet", "candy", "chocolate", "choc", "lollies", "gummies"]),
        (["chocolate"], ["choc", "chocolate bar", "bar of chocolate"]),
        (["sugar", "sugary drinks", "fizzy drinks", "soda"], ["coke", "fizzy drink", "soda", "can of coke"]),
        (["social media"], ["tiktok", "instagram", "insta", "twitter", "facebook", "reddit", "scrolling", "doomscrolling"]),
        (["gaming", "video games", "games"], ["gaming", "video games", "playstation", "xbox"]),
        (["gambling", "betting"], ["bet", "bets", "flutter", "slots", "scratchcard", "scratch card"]),
        (["junk food", "takeaway", "fast food"], ["takeaway", "takeout", "fast food", "maccies", "mcdonald's", "kebab", "pizza"]),
        (["snacks", "snacking"], ["snack", "crisps", "biscuits", "cookies"]),
    ]

    /// The built-in other names for a habit called `name`, or nil when none are known for it.
    public static func forName(_ name: String) -> [String]? {
        let k = HabitRules.key(name)
        return lists.first { $0.names.contains(k) }?.aliases
    }

    /// The built-in names for `name` that no other habit already answers to, by name or other name, and that are not
    /// `name` itself. A word two habits share would make the parser ask "Which one?".
    public static func fill(_ name: String, besides habits: [Habit], except: String? = nil) -> [String]? {
        guard let list = forName(name) else { return nil }
        let taken = Set(
            habits.filter { $0.id != except && !$0.locked }
                .flatMap { [$0.name] + ($0.aliases ?? []) }.map(HabitRules.key))
        let own = HabitRules.key(name)
        return list.filter { !taken.contains(HabitRules.key($0)) && HabitRules.key($0) != own }
    }
}

extension HabitRules {
    static let aliasesSchema = Schema.array(
        items: .string(minUTF16: 1, maxUTF16: TextBound.alias.limit, refusal: .long), maxItems: Limits.maxAliases,
        refusal: .tooManyTags)

    /// Trimmed, blanks and repeats (ignoring case) dropped, and never the habit's own name.
    static func aliases(_ list: [String], name: String) -> [String] {
        var seen: Set<String> = [key(name)]
        return list.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert(key($0)).inserted }
    }

    /// "“tiktok” now logs Social media." for one name added, "Removed “cigs” from Cigarettes." for one removed.
    static func aliasesSummary(old: [String], new: [String], name: String) -> String? {
        let before = Set(old.map(key))
        let after = Set(new.map(key))
        let added = new.filter { !before.contains(key($0)) }
        let removed = old.filter { !after.contains(key($0)) }
        if added.count == 1 && removed.isEmpty { return "“\(added[0])” now logs \(name)." }
        if removed.count == 1 && added.isEmpty { return "Removed “\(removed[0])” from \(name)." }
        if !added.isEmpty || !removed.isEmpty { return "Changed the other names for \(name)." }
        return nil
    }
}
