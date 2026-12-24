import CoachPhone
import Foundation

// The long replies as the phone reads them: each from its own checked field beside the envelope (`reply.letter`,
// `reply.week`, `reply.finding`; `docs/architecture/server.md`). A reply without its field reads as none.

struct LetterReply: Equatable {
    var sections: [(heading: String, body: String)]
    var toTest: [(title: String, why: String)] = []
    /// The passages the server's checks left out, by kind and check.
    var left: [LeftOut] = []

    static func == (a: LetterReply, b: LetterReply) -> Bool {
        a.sections.map { [$0.heading, $0.body] } == b.sections.map { [$0.heading, $0.body] } && a.left == b.left
            && a.toTest.map { [$0.title, $0.why] } == b.toTest.map { [$0.title, $0.why] }
    }

    /// Nil under two sections: the server never sends a letter that short.
    init?(_ reply: Reply?) {
        guard let letter = reply?.letter else { return nil }
        let sections = (letter["sections"]?.array ?? []).compactMap { s -> (heading: String, body: String)? in
            guard let heading = s["heading"]?.string, let body = s["body"]?.string, !heading.isEmpty, !body.isEmpty
            else { return nil }
            return (heading, body)
        }
        guard sections.count >= 2 else { return nil }
        self.sections = sections
        toTest = (letter["toTest"]?.array ?? []).compactMap { t -> (title: String, why: String)? in
            guard let title = t["title"]?.string, let why = t["why"]?.string else { return nil }
            return (title, why)
        }
        left = LeftOut.list(letter["left"])
    }
}

/// The week's read: one verdict line and a few sentences.
struct WeekReply: Equatable {
    var verdict: String
    var text: String

    init?(_ reply: Reply?) {
        guard let week = reply?.week, let verdict = week["verdict"]?.string, let text = week["text"]?.string,
            !verdict.isEmpty, !text.isEmpty
        else { return nil }
        self.verdict = verdict
        self.text = text
    }

    init(verdict: String, text: String) {
        self.verdict = verdict
        self.text = text
    }

    /// The phone's own digits check (`coach-brain.md` 7): every numeral in the words is one the phone sent, else
    /// the words are not shown. `sent`: every figure and day of the week as the phone wrote them.
    func passes(sent: [String]) -> Bool { Self.passes(verdict + "\n" + text, sent: sent) }

    static func passes(_ words: String, sent: [String]) -> Bool {
        let allowed = Set(sent.flatMap(numerals))
        return numerals(words).allSatisfy(allowed.contains)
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
        guard let finding = reply?.finding, let headline = finding["headline"]?.string, !headline.isEmpty else { return nil }
        self.headline = headline
        body = finding["body"]?.string ?? ""
        restsOn = (finding["restsOn"]?.array ?? []).compactMap(\.string)
    }
}
