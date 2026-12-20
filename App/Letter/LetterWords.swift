import CoachPhone
import Engine
import Foundation
import Store

enum LetterWords {
    /// "Mon 1 Jun to Mon 30 Nov": the days the letter covers.
    @MainActor static func title(_ letter: SavedLetter, journal: JournalModel) -> String {
        let from = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.fromMs) / 1000))
        let to = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.toMs) / 1000))
        return "\(journal.dayWords(from)) to \(journal.dayWords(to))"
    }

    /// "Sends 2,104 entries and 143 notes.": the confirm's size line.
    static func sends(_ payload: LetterPayload) -> String {
        if payload.isEmpty { return "Nothing logged in these months." }
        let c = payload.counts
        let notes = c.entryNotes + c.dayNotes
        let entries = count(c.entries, "entry", "entries")
        return notes == 0 ? "Sends \(entries)." : "Sends \(entries) and \(count(notes, "note", "notes"))."
    }

    /// The notes line on "See everything sent".
    static func notes(_ c: LetterCounts, notesTicked: Bool) -> String {
        guard notesTicked else { return "No notes or tags: Notes isn't allowed." }
        var parts = [count(c.entryNotes, "note on an entry", "notes on entries"), count(c.dayNotes, "day note", "day notes")]
        if c.followUps > 0 { parts.append(count(c.followUps, "answer to a question", "answers to questions")) }
        return ListFormatter.localizedString(byJoining: parts) + "."
    }

    /// What the letter rested on, as its receipt: written when, what went, what the checks left out. `left`: each
    /// passage left out by kind and check; without them, a letter's count alone.
    @MainActor static func receipt(_ letter: SavedLetter, left: [LeftOut] = [], journal: JournalModel) -> [String] {
        let written = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.writtenAtMs) / 1000))
        let c = letter.counts
        var lines = ["Written \(journal.dayWords(written)) from \(count(c.entries, "entry", "entries")) and \(count(c.entryNotes + c.dayNotes, "note", "notes"))."]
        if letter.shortened { lines.append("Earlier days didn't fit.") }
        if !left.isEmpty {
            lines += LeftOut.lines(left)
        } else if letter.withheld > 0 {
            lines.append("\(count(letter.withheld, "passage", "passages")) left out: \(letter.withheld == 1 ? "it" : "they") didn't match what was sent.")
        }
        return lines
    }

    /// The letter as plain text, for Share, Print and Copy.
    @MainActor static func plain(_ letter: SavedLetter, journal: JournalModel) -> String {
        var out = [title(letter, journal: journal)]
        out += letter.sections.map { "\($0.heading)\n\($0.body)" }
        if !letter.toTest.isEmpty {
            out.append((["Worth trying"] + letter.toTest.map { "\($0.title): \($0.why)" }).joined(separator: "\n"))
        }
        return out.joined(separator: "\n\n")
    }

    static func failure(_ reason: Reason) -> String {
        switch reason {
        case .other, .invalid: "The letter didn't pass its checks. Nothing was saved."
        default: WorkingWords.failure(reason)
        }
    }

    static func count(_ n: Int64, _ one: String, _ many: String) -> String {
        "\(n.formatted(.number)) \(n == 1 ? one : many)"
    }
}
