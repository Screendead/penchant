import Foundation
import Store

enum LetterWords {
    /// "Mon 1 Jun to Mon 30 Nov": the days the letter covers.
    @MainActor static func title(_ letter: SavedLetter, journal: JournalModel) -> String {
        let from = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.fromMs) / 1000))
        let to = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.toMs) / 1000))
        return "\(journal.dayWords(from)) to \(journal.dayWords(to))"
    }
}
