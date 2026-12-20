import CoachPhone
import Foundation

// The long replies as the phone reads them. The server sends each one's own field beside the envelope
// (`reply.letter`, `reply.week`, `reply.finding`; `docs/architecture/server.md`), but this build's `Reply` keeps only
// `text`, `blocks` and `actions`, so each is read back from `text`, which the server writes from the checked
// value: a letter's sections as "heading\nbody" joined by a blank line, a week as "verdict\n\ntext", a look as
// "headline\n\nbody". When `Reply` carries the fields, these read them instead.

struct LetterReply: Equatable {
    var sections: [(heading: String, body: String)]
    var toTest: [(title: String, why: String)] = []
    /// The passages the server's checks left out, by kind.
    var withheld: [String] = []

    static func == (a: LetterReply, b: LetterReply) -> Bool {
        a.sections.map { [$0.heading, $0.body] } == b.sections.map { [$0.heading, $0.body] } && a.withheld == b.withheld
            && a.toTest.map { [$0.title, $0.why] } == b.toTest.map { [$0.title, $0.why] }
    }

    /// Nil when the text holds under two sections: the server never sends a letter that short.
    init?(_ reply: Reply?) {
        guard let reply else { return nil }
        let parts = reply.text.components(separatedBy: "\n\n").compactMap { chunk -> (String, String)? in
            let lines = chunk.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard lines.count == 2 else { return nil }
            let heading = lines[0].trimmingCharacters(in: .whitespaces)
            let body = lines[1].trimmingCharacters(in: .whitespacesAndNewlines)
            return heading.isEmpty || body.isEmpty ? nil : (heading, body)
        }
        guard parts.count >= 2 else { return nil }
        sections = parts.map { (heading: $0.0, body: $0.1) }
    }
}

/// The week's read: one verdict line and a few sentences.
struct WeekReply: Equatable {
    var verdict: String
    var text: String

    init?(_ reply: Reply?) {
        guard let reply else { return nil }
        let parts = reply.text.components(separatedBy: "\n\n")
        guard parts.count >= 2 else { return nil }
        verdict = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        text = parts.dropFirst().joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if verdict.isEmpty || text.isEmpty { return nil }
    }

    init(verdict: String, text: String) {
        self.verdict = verdict
        self.text = text
    }

    /// The phone's own digits check (`coach-brain.md` 7): every numeral in the words is one the phone sent, else
    /// the words are not shown. `sent`: every figure and day of the week as the phone wrote them.
    func passes(sent: [String]) -> Bool {
        let allowed = Set(sent.flatMap(Self.numerals))
        return Self.numerals(verdict + "\n" + text).allSatisfy(allowed.contains)
    }

    static func numerals(_ s: String) -> [String] {
        let pattern = /\d+(?:[.:]\d+)*/
        return s.matches(of: pattern).map { String($0.output) }
    }
}

/// The deeper look's end: a headline and a few sentences, with the rows it rests on as table blocks.
struct LookReply: Equatable {
    var headline: String
    var body: String
    /// The query ids whose rows it rests on.
    var restsOn: [String]

    init?(_ reply: Reply?) {
        guard let reply else { return nil }
        let parts = reply.text.components(separatedBy: "\n\n")
        guard let first = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines), !first.isEmpty else { return nil }
        headline = first
        body = parts.dropFirst().joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        restsOn = reply.blocks.filter { $0.type == "table" }.compactMap { $0.fields["query"]?.string }
    }
}
