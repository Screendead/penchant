import Actions
import Engine
import Foundation
import Store
import Testing

@testable import CoachPhone

// M2's parser bar (`coach-brain.md` 3.3): at least 80 of these 100 logging phrasings read whole and right, and every
// other one that holds an entry still gives the review card something read. Taken from the 2026-12-17 UAT reports
// (Zoe's sentences, "log my wine", "had a craving, didn't smoke", "felt flat") and plain logging as people type it.
// Each expectation is what the words mean, not what the parser manages, so a miss stays a miss.

enum Bar {
    static let habits: [WordsHabit] = [
        WordsHabit(id: "coffee", name: "Coffee", unitLabel: "cups", unitSingular: "cup", createdAtMs: 1000),
        WordsHabit(id: "cigs", name: "Cigarettes", unitLabel: "cigs", unitSingular: "cig", createdAtMs: 2000),
        WordsHabit(id: "social", name: "Social media", unit: .minute, createdAtMs: 3000),
        WordsHabit(id: "wine", name: "Wine", unitLabel: "glasses", unitSingular: "glass", createdAtMs: 4000),
        WordsHabit(id: "beer", name: "Beer", unitLabel: "pints", unitSingular: "pint", createdAtMs: 5000),
        WordsHabit(id: "vape", name: "Vape", unit: .puff, createdAtMs: 6000),
    ]
    static let moods: [String: MoodWord] = [
        "anxious": MoodWord(family: "fear", word: "anxious"), "stressed": MoodWord(family: "fear", word: "stressed"),
        "on edge": MoodWord(family: "fear", word: "on-edge"), "flat": MoodWord(family: "sadness", word: "flat"),
        "low": MoodWord(family: "sadness", word: "low"), "sad": MoodWord(family: "sadness"),
        "tired": MoodWord(family: "sadness", word: "tired"), "calm": MoodWord(family: "joy", word: "calm"),
        "happy": MoodWord(family: "joy"), "good": MoodWord(family: "joy", word: "good"),
        "angry": MoodWord(family: "anger"), "irritable": MoodWord(family: "anger", word: "irritable"),
    ]
    static let parser = WordsParser(habits: habits, model: Vectors.london, moodWords: moods)
    /// The same habits with the built-in other names a new habit of each name gets.
    static let aliased: WordsParser = {
        var taken = Set(habits.map { $0.name.lowercased() })
        let filled = habits.map { h in
            var h = h
            h.aliases = (BuiltInAliases.forName(h.name) ?? []).filter { taken.insert($0.lowercased()).inserted }
            return h
        }
        return WordsParser(habits: filled, model: Vectors.london, moodWords: moods)
    }()

    /// Expected readings: "coffee 2", "mood anxious", "wheel 7", "weight 82.4 kg", joined by "; ". A number for mood
    /// saves nothing by itself: it opens the wheel.
    static let phrasings: [(String, String)] = [
        // Zoe (UAT 2026-12-17)
        ("2 coffees, 3 cigs", "coffee 2; cigs 3"),
        ("had 2 coffees this morning and like 3 cigs, plus maybe an hour on tiktok", "coffee 2; cigs 3; social 60"),
        ("had 2 coffees this morning, smoked 3 cigs and was on tiktok like an hour", "coffee 2; cigs 3; social 60"),
        ("two coffees", "coffee 2"),
        ("log my wine", "wine 1"),
        ("had a craving, didn't smoke", "urge cigs"),
        ("felt flat", "mood flat"),
        ("feeling anxious", "mood anxious"),
        ("weighed 82", "weight 82 kg"),
        ("82.4 kg", "weight 82.4 kg"),
        ("a pint at 6", "beer 1"),
        // plain logging
        ("two coffees and a 7 for mood", "coffee 2; wheel 7"),
        ("had a glass of wine with dinner", "wine 1"),
        ("3 cigs", "cigs 3"),
        ("vaped twice", "vape 2"),
        ("a coffee", "coffee 1"),
        ("1 coffee", "coffee 1"),
        ("coffee x2", "coffee 2"),
        ("2x coffee", "coffee 2"),
        ("another coffee", "coffee 1"),
        ("one more coffee", "coffee 1"),
        ("3 cups of coffee", "coffee 3"),
        ("a cup of coffee at 8", "coffee 1"),
        ("2 coffees at 9am", "coffee 2"),
        ("coffee at 10:30", "coffee 1"),
        ("had a coffee an hour ago", "coffee 1"),
        ("2 coffees this morning", "coffee 2"),
        ("2 cigarettes", "cigs 2"),
        ("a cigarette", "cigs 1"),
        ("smoked a cig", "cigs 1"),
        ("smoked 4 cigs today", "cigs 4"),
        ("5 cigs yesterday", "cigs 5"),
        ("a cig after lunch", "cigs 1"),
        ("cig", "cigs 1"),
        ("2 cigs and a coffee", "cigs 2; coffee 1"),
        ("one cig", "cigs 1"),
        ("had 3 cigarettes this afternoon", "cigs 3"),
        ("a smoke", "cigs 1"),
        ("a glass of wine", "wine 1"),
        ("2 glasses of wine", "wine 2"),
        ("two glasses of wine last night", "wine 2"),
        ("half a glass of wine", "wine 0.5"),
        ("a bottle of wine", "wine 1"),
        ("wine x3", "wine 3"),
        ("3 wines", "wine 3"),
        ("glass of wine", "wine 1"),
        ("a pint", "beer 1"),
        ("2 pints", "beer 2"),
        ("a pint of beer", "beer 1"),
        ("three pints last night", "beer 3"),
        ("4 beers on saturday", "beer 4"),
        ("a beer after work", "beer 1"),
        ("half a pint", "beer 0.5"),
        ("2 beers and a glass of wine", "beer 2; wine 1"),
        ("a couple of beers", "beer 2"),
        ("a few pints", "beer 3"),
        ("pint at 7pm", "beer 1"),
        ("vaped 3 times", "vape 3"),
        ("10 puffs", "vape 10"),
        ("vape 5 puffs", "vape 5"),
        ("vaped", "vape 1"),
        ("a few puffs on the vape", "vape 3"),
        ("20 puffs today", "vape 20"),
        ("vaped once this morning", "vape 1"),
        ("30 minutes of social media", "social 30"),
        ("30 min social media", "social 30"),
        ("an hour on social media", "social 60"),
        ("45 mins on instagram", "social 45"),
        ("social media 20 minutes", "social 20"),
        ("2 hours of social media last night", "social 120"),
        ("15 minutes social", "social 15"),
        ("2 coffees 3 cigs 1 pint", "coffee 2; cigs 3; beer 1"),
        ("coffee 2, cigs 4", "coffee 2; cigs 4"),
        ("2 coffees and 3 cigs and a pint", "coffee 2; cigs 3; beer 1"),
        ("3 cigs and 2 glasses of wine yesterday", "cigs 3; wine 2"),
        ("2 coffees then 3 cigs", "coffee 2; cigs 3"),
        ("a coffee and a cig", "coffee 1; cigs 1"),
        ("a pint and 2 cigs at 9", "beer 1; cigs 2"),
        ("coffee and a cig", "coffee 1; cigs 1"),
        ("had a coffee with breakfast", "coffee 1"),
        ("a coffee at lunch", "coffee 1"),
        ("2 glasses of wine with dinner", "wine 2"),
        ("a pint 2 days ago", "beer 1"),
        ("3 cigs on monday", "cigs 3"),
        ("two pints on friday night", "beer 2"),
        // moods and weight
        ("feeling stressed", "mood stressed"),
        ("felt anxious and had 3 cigs", "mood anxious; cigs 3"),
        ("tired, 2 coffees", "mood tired; coffee 2"),
        ("mood: calm", "mood calm"),
        ("felt a bit low", "mood low"),
        ("feeling on edge", "mood on-edge"),
        ("felt flat, 3 out of 7", "mood flat; wheel 3"),
        ("weighed 82.4kg", "weight 82.4 kg"),
        ("weight 81.9", "weight 81.9 kg"),
        ("180 lbs", "weight 180 lb"),
        ("weighed in at 79.5 kg this morning", "weight 79.5 kg"),
        // urges
        ("had a craving for a cig", "urge cigs"),
        ("urge to vape", "urge vape"),
        ("craving a cigarette but didn't", "urge cigs"),
        ("strong urge for wine", "urge wine"),
    ]

    struct Read: Equatable {
        var entries: [String] = []
        var moods: [String] = []
        var wheel: [String] = []
        var weights: [String] = []
        var urges: [String] = []
    }

    static func expected(_ spec: String) -> Read {
        var r = Read()
        for part in spec.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            let w = part.split(separator: " ", maxSplits: 1).map(String.init)
            switch w[0] {
            case "mood": r.moods.append(w[1])
            case "wheel": r.wheel.append(w[1])
            case "weight": r.weights.append(w[1])
            case "urge": r.urges.append(w[1])
            default: r.entries.append(part)
            }
        }
        return r
    }

    static func number(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(x) }

    /// What the parser read whole, in the expectation's words; nil when it did not read the sentence whole.
    static func whole(_ text: String, _ parser: WordsParser = parser) -> Read? {
        let result = parser.read(text, now: Words.now)
        guard case .handled(let lines, _) = result.outcome else { return nil }
        return Read(
            entries: lines.map { "\($0.input.habitId) \(number($0.input.quantity))" },
            moods: result.moods.map { $0.word ?? $0.family }, wheel: result.ratings.map { "\($0.said)" },
            weights: result.weights.map { "\(number($0.value)) \($0.unit == .pounds ? "lb" : "kg")" },
            urges: result.urges.map { $0.habitId ?? "?" })
    }

    /// Something for the review card: an entry, a named habit, a habit to add, a mood, a weight or an urge.
    static func readSomething(_ text: String, _ parser: WordsParser = parser) -> Bool {
        let result = parser.read(text, now: Words.now)
        if !result.moods.isEmpty || !result.ratings.isEmpty || !result.weights.isEmpty || !result.urges.isEmpty { return true }
        switch result.outcome {
        case .handled(let lines, _): return !lines.isEmpty
        case .clarify: return true
        case .notRoutine(let hint?): return !hint.read.isEmpty || !hint.named.isEmpty || hint.addHabit != nil
        case .notRoutine(nil): return false
        }
    }
}

@Test func theBarHasAHundredPhrasings() {
    #expect(Bar.phrasings.count == 100)
    #expect(Set(Bar.phrasings.map(\.0)).count == 100)
}

@Test func atLeastEightyInAHundredReadWhole() {
    func score(_ parser: WordsParser, _ label: String) -> Int {
        var misses: [String] = []
        for (text, spec) in Bar.phrasings where Bar.whole(text, parser) != Bar.expected(spec) {
            misses.append("\(text) -> \(Bar.whole(text, parser).map { "\($0)" } ?? "not whole")")
        }
        let score = Bar.phrasings.count - misses.count
        print("PARSER BAR (\(label)): \(score) of \(Bar.phrasings.count) read whole\n  " + misses.joined(separator: "\n  "))
        return score
    }
    let without = score(Bar.parser, "no other names")
    let with = score(Bar.aliased, "built-in other names")
    #expect(without >= 80)
    #expect(with >= without, "the built-in other names lose phrasings")
}

@Test(arguments: [false, true]) func nothingReadWholeIsWrong(_ aliased: Bool) {
    // A whole reading that differs from the words is worse than a review card.
    let parser = aliased ? Bar.aliased : Bar.parser
    for (text, spec) in Bar.phrasings {
        if let read = Bar.whole(text, parser) { #expect(read == Bar.expected(spec), "\(text)") }
    }
}

@Test(arguments: [false, true]) func everyMissStillGivesTheReviewCardSomething(_ aliased: Bool) {
    let parser = aliased ? Bar.aliased : Bar.parser
    for (text, spec) in Bar.phrasings where Bar.whole(text, parser) == nil {
        let e = Bar.expected(spec)
        guard !(e.entries + e.moods + e.wheel + e.weights + e.urges).isEmpty else { continue }
        #expect(Bar.readSomething(text, parser), "REVIEW EMPTY: \(text)")
    }
}
