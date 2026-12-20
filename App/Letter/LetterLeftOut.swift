import CoachPhone
import Foundation

/// A passage the server's checks left out of a letter: its kind (`section`, `toTest`) and the check's code
/// (`quote`, `number`, `number_word`, `term`, `mistyped`), never its text.
struct LeftOut: Codable, Hashable, Sendable {
    let kind: String
    let reason: String

    init(kind: String, reason: String) {
        self.kind = kind
        // A code may carry what it caught after a colon (`number:12`); only the code is kept.
        self.reason = String(reason.split(separator: ":", maxSplits: 1).first ?? "")
    }

    /// `[{kind, reason}]` from `reply.letter.left` or a failed letter's `done.withheld`.
    static func list(_ value: WireValue?) -> [LeftOut] {
        (value?.array ?? []).compactMap { item in
            guard let kind = item["kind"]?.string else { return nil }
            return LeftOut(kind: kind, reason: item["reason"]?.string ?? "")
        }
    }

    /// "1 section left out: it gave a figure that wasn't sent.", one line per kind and check.
    static func lines(_ left: [LeftOut]) -> [String] {
        var groups: [LeftOut: Int] = [:]
        var order: [LeftOut] = []
        for item in left {
            if groups[item] == nil { order.append(item) }
            groups[item, default: 0] += 1
        }
        return order.map { item in
            let n = groups[item] ?? 0
            let (one, many) = noun(item.kind)
            return "\(n) \(n == 1 ? one : many) left out: \(n == 1 ? "it" : "they") \(predicate(item.reason))."
        }
    }

    static func noun(_ kind: String) -> (String, String) {
        switch kind {
        case "section": ("section", "sections")
        case "toTest": ("suggestion", "suggestions")
        default: ("passage", "passages")
        }
    }

    static func predicate(_ code: String) -> String {
        switch code {
        case "quote": "quoted words that aren't in your notes"
        case "number": "gave a figure that wasn't sent"
        case "number_word": "wrote a number as a word"
        case "term": "used a judging or medical word"
        case "mistyped": "came back incomplete"
        default: "didn't match what was sent"
        }
    }
}

/// What each saved letter's checks left out, by letter id, in its own sealed device file: the letters file keeps
/// the frozen app's format, which holds only a count.
enum LettersLeftFile {
    static let file = "letters-left"

    @MainActor static func read(_ journal: JournalModel) -> [String: [LeftOut]] {
        journal.deviceFile(file)?.read([String: [LeftOut]].self) ?? [:]
    }

    @MainActor static func write(_ all: [String: [LeftOut]], _ journal: JournalModel) {
        journal.deviceFile(file)?.write(all)
    }
}
