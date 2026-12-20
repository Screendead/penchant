import Engine
import Foundation
import Store

/// Saved letters, in the sealed `letters` device file the frozen app also wrote: newest first, nothing on a server.
extension PatternsModel {
    func loadLetters(_ journal: JournalModel) {
        letters = LettersFile.read(journal.deviceFile(LettersFile.file)?.read())
    }

    func saveLetter(_ letter: SavedLetter, journal: JournalModel) {
        letters = [letter] + letters.filter { $0.id != letter.id }
        journal.deviceFile(LettersFile.file)?.write(LettersFile.payload(letters))
    }

    func deleteLetter(id: String, journal: JournalModel) {
        letters.removeAll { $0.id == id }
        journal.deviceFile(LettersFile.file)?.write(LettersFile.payload(letters))
    }
}
