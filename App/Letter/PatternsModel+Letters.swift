import Engine
import Foundation
import Store

/// Saved letters, from the sealed `letters` device file.
extension PatternsModel {
    /// The long owner reads `LettersFile` from the journal's device files here.
    func loadLetters(_ journal: JournalModel) {}
}
