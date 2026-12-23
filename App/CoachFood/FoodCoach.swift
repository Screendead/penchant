import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// Food by talk: which words are about it, and a proposed meal as a row to tick.
@MainActor enum FoodCoach {
    static let foodWords: Set<String> = [
        "food", "foods", "meal", "meals", "ate", "eat", "eaten", "eating", "breakfast", "brunch", "lunch", "dinner",
        "supper", "snack", "snacks", "protein", "calorie", "calories", "kcal", "carb", "carbs", "fat", "fibre",
        "fiber", "sugar", "salt", "macros", "diet", "hungry", "portion", "recipe", "cooked", "nutrition",
        "breakfasts", "lunches", "dinners", "suppers", "recipes", "cook", "cooking", "kitchen", "fridge", "freezer",
        "cupboard", "groceries",
    ]

    /// A food word, or the name of a saved food or of something eaten this week.
    static func aboutFood(_ text: String, journal: JournalModel) -> Bool {
        let lower = text.lowercased()
        let words = lower.split { !$0.isLetter }.map(String.init)
        if words.contains(where: foodWords.contains) { return true }
        let names =
            journal.coachState.foods.map(\.name)
            + FoodParts.recent(journal).flatMap { $0.meal.items.map(\.name) }
        return names.contains { name in
            let n = name.lowercased().trimmingCharacters(in: .whitespaces)
            return n.count >= 3 && lower.contains(n)
        }
    }

    static func decode<T: Decodable>(_ type: T.Type, _ value: WireValue) -> T? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func wire(_ value: some Encodable) -> WireValue? {
        (try? JSONEncoder().encode(value)).flatMap { try? JSONDecoder().decode(WireValue.self, from: $0) }
    }

    static func review(_ kind: ReviewItem.Kind, line: String) -> ReviewItem {
        ReviewItem(id: UUID().uuidString, kind: kind, ticked: true, line: line)
    }

    /// "13:00 Soup and bread · 420 kcal · 14 g protein".
    static func mealLine(_ input: MealLog.Input, journal: JournalModel) -> String {
        let words = input.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let when = [input.time, words].compactMap { $0 }.joined(separator: " ")
        guard input.items.contains(where: { $0.nutrients?.isEmpty == false }) else { return when }
        return when + " · " + MealWords.figures(input.items, journal: journal)
    }
}
