import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// Food by talk: its actions read, and a proposed meal as a row.
@MainActor enum FoodCoach {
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
