import Actions
import Engine
import Foundation
import Store

/// A row of a review card in words, worked out from what it would save, so a changed amount reads as changed.
struct ReviewWords {
    /// "Booze, 1 glass".
    var title: String
    /// "22:00, Wed 23 Dec".
    var when: String?
    /// "well above usual", the note, a meal's size and figures.
    var more: [String] = []
    /// "Booze, 1 drink": what a drink counts as, on a line of its own.
    var counts: String?

    /// A figure keeps its unit when the line breaks.
    var detail: String? {
        let parts = [when].compactMap { $0 } + unbroken
        let lines = [counts, parts.isEmpty ? nil : parts.joined(separator: " · ")].compactMap { $0 }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    /// `more`, each of a line's length kept on one: a line never ends in "~40" with "g protein" on the next.
    var unbroken: [String] { more.map { $0.count > 24 ? $0 : $0.replacing(" ", with: "\u{00A0}") } }
    /// The change once saved, as `ChangeRow` reads a receipt: the title, then the rest.
    var receipt: String { [title, when].compactMap { $0 }.joined(separator: " · ") }
}

extension ReviewItem {
    /// A habit named with no amount.
    static let howMany = "how many?"
    var asksHowMany: Bool { line.hasSuffix(Self.howMany) }
    /// A row that saves something when ticked.
    var savable: Bool { if case .unread = kind { false } else { true } }
}

extension JournalModel {
    func words(_ meal: MealLog.Input) -> ReviewWords {
        let day = DayKey(parsing: meal.day).flatMap { $0 == today ? nil : dayWords($0) }
        let when = [meal.time, day].compactMap { $0 }.joined(separator: ", ")
        let known = meal.items.contains { $0.nutrients?.isEmpty == false }
        let figures = known ? MealWords.figures(meal.items, journal: self).components(separatedBy: " · ") : []
        let notes = meal.items.flatMap { $0.counts ?? [] }.compactMap(\.note).filter { !$0.isEmpty }.map { "“\($0)”" }
        return ReviewWords(
            title: meal.text.trimmingCharacters(in: .whitespacesAndNewlines).capitalizedFirst, when: when.isEmpty ? nil : when,
            more: [MealWords.size(meal.items, journal: self)].compactMap { $0 } + figures + notes, counts: countWords(meal.items))
    }

    func words(_ row: ReviewItem) -> ReviewWords {
        switch row.kind {
        case .entry(let input):
            guard let habit = habit(input.habitId) else { break }
            if row.asksHowMany, !row.ticked { return ReviewWords(title: habit.name, more: [ReviewItem.howMany.capitalizedFirst]) }
            let at = input.at ?? clock()
            let day = days.day(containing: at)
            var said = ReviewWords(
                title: "\(habit.name), \(amountWords(input.quantity, of: habit))",
                when: timeWords(at) + (day == today ? "" : ", \(dayWords(day))"))
            if context(via: .coach).farAboveUsual(habit.id, input.quantity) { said.more.append("well above usual") }
            if let note = input.note, !note.isEmpty { said.more.append("“\(note)”") }
            return said
        case .meal(let input): return words(input)
        case .mood, .urge, .weight, .note, .unread: break
        }
        let parts = row.line.components(separatedBy: " · ")
        return ReviewWords(title: parts[0], more: Array(parts.dropFirst()))
    }
}
