import Engine
import Foundation
import Store

/// Saved letters, in the sealed `letters` device file the frozen app also wrote: newest first, nothing on a server.
extension PatternsModel {
    func loadLetters(_ journal: JournalModel) {
        letters = LettersFile.read(journal.deviceFile(LettersFile.file)?.read())
    }

    /// `left`: what the server's checks left out, kept beside the letters file by id.
    func saveLetter(_ letter: SavedLetter, left: [LeftOut] = [], journal: JournalModel) {
        letters = [letter] + letters.filter { $0.id != letter.id }
        journal.deviceFile(LettersFile.file)?.write(LettersFile.payload(letters))
        let kept: [LeftOut]? = left.isEmpty ? nil : left
        var all = LettersLeftFile.read(journal)
        guard all[letter.id] != kept else { return }
        all[letter.id] = kept
        LettersLeftFile.write(all, journal)
    }

    func deleteLetter(id: String, journal: JournalModel) {
        letters.removeAll { $0.id == id }
        journal.deviceFile(LettersFile.file)?.write(LettersFile.payload(letters))
        var all = LettersLeftFile.read(journal)
        guard all.removeValue(forKey: id) != nil else { return }
        LettersLeftFile.write(all, journal)
    }
}
