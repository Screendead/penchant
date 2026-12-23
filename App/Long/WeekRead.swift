import CoachPhone
import CryptoKit
import Engine
import Foundation
import Store

// The weekly read (`insights-and-models.md` 7, `coach-brain.md` 5.2): one `week` turn on `coachLong` over the
// figures card's numbers and ids only, on the first open after the week ends. Its words are shown only when every
// numeral in them is one the phone sent; otherwise the figures card stands alone.

/// One finished week's figures as `parts.week` carries them: every number a string of digits as the phone wrote
/// it, habits by their number on the context card.
struct WeekFiguresSent: Equatable {
    struct Habit: Equatable {
        var n: Int
        var total: String
        var usual: String?
        var entries: String
        var days: String
        var urges: (total: String, passed: String)?

        static func == (a: Habit, b: Habit) -> Bool {
            a.n == b.n && a.total == b.total && a.usual == b.usual && a.entries == b.entries && a.days == b.days
                && a.urges?.total == b.urges?.total && a.urges?.passed == b.urges?.passed
        }
    }

    struct Call: Equatable {
        var n: Int
        var guess: String
        var actual: String
        var score: String
    }

    var week: DayKey
    var habits: [Habit]
    var training: (done: String, planned: String, weeksInARow: String)?
    var calls: [Call] = []
    /// Mondays of earlier weeks never graded: the app was not opened.
    var skipped: [DayKey] = []

    static func == (a: WeekFiguresSent, b: WeekFiguresSent) -> Bool {
        a.week == b.week && a.habits == b.habits && a.calls == b.calls && a.skipped == b.skipped
            && a.training?.done == b.training?.done && a.training?.planned == b.training?.planned
            && a.training?.weeksInARow == b.training?.weeksInARow
    }

    var areas: Set<CoachArea> {
        var out: Set<CoachArea> = [.habits]
        if training != nil { out.insert(.training) }
        return out
    }

    var wire: WireValue {
        let habitRows: [WireValue] = habits.map { h in
            var o: [String: WireValue] = [
                "n": .number(Double(h.n)), "total": .string(h.total), "usual": h.usual.map(WireValue.string) ?? .null,
                "entries": .string(h.entries), "days": .string(h.days),
            ]
            if let u = h.urges { o["urges"] = .object(["total": .string(u.total), "passed": .string(u.passed)]) }
            return .object(o)
        }
        let trainingValue: WireValue = training.map {
            .object(["done": .string($0.done), "planned": .string($0.planned), "weeksInARow": .string($0.weeksInARow)])
        } ?? .null
        return .object([
            "week": .string(week.text), "habits": .array(habitRows), "training": trainingValue,
            "calls": .array(
                calls.map {
                    .object([
                        "n": .number(Double($0.n)), "guess": .string($0.guess), "actual": .string($0.actual), "score": .string($0.score),
                    ])
                }),
            "patterns": .array([]), "skipped": .array(skipped.map { .string($0.text) }),
        ])
    }

    /// Every figure and day the words may use, for the phone's digits check.
    var sent: [String] {
        let weeks = [week] + skipped
        var out = weeks.flatMap { [$0.text, $0.adding(days: 6).text] }
        out += weeks.flatMap { [String($0.day), String($0.month), String($0.adding(days: 6).day), String($0.adding(days: 6).month)] }
        for h in habits {
            out += [h.total, h.entries, h.days] + (h.usual.map { [$0] } ?? [])
            if let u = h.urges { out += [u.total, u.passed] }
        }
        if let t = training { out += [t.done, t.planned, t.weeksInARow] }
        out += calls.flatMap { [$0.guess, $0.actual, $0.score] }
        return out
    }
}

enum WeekRead {
    /// The week's words, or nil: no consent for these figures, a failed or stopped turn, or words that fail the
    /// digits check. The turn is charged only when it ends with words.
    @MainActor static func words(
        for figures: WeekFiguresSent, coach: CoachCenter, context: PhoneTierContext, turn: LongTurn = LongTurn(.week),
        turnId: String = UUID().uuidString
    ) async -> WeekReply? {
        guard await coach.gate(needs: figures.areas) == .open else { return nil }
        let part = AttachedPart(.habits, figures.wire, count: "\(figures.habits.count) habits' week")
        guard
            let outcome = await turn.run(
                coach: coach, context: context, trigger: .weekReady, parts: ["week": part], turnId: turnId),
            outcome.reason == .ok, let reply = WeekReply(outcome.reply), reply.passes(sent: figures.sent)
        else { return nil }
        return reply
    }

    /// What the weekly card sets as `\.weekWords`: the read kept with the week, or for the latest finished week a new
    /// one. Words written before a change to the week's figures no longer pass and are asked for again. The grade stays
    /// nil: the read's verdict is a habits line, not the coach's training grade.
    @MainActor static func source(_ app: AppModel) -> @MainActor @Sendable (WeeklyCard) async -> WeekCoachWords? {
        { [weak app] card in
            guard let app, let journal = app.journal, let coach = app.coach, let settings = app.settings else { return nil }
            let patterns = app.patterns
            let entries = await journal.entries(from: card.week)
            let days = WeekReads.days(entries, journal: journal)
            guard let figures = WeekFiguresSent(card, journal: journal, days: days, skipped: patterns.weeksSkipped) else {
                return nil
            }
            if let kept = patterns.words(for: card.week, journal), WeekReply.passes(kept, sent: figures.sent) {
                return WeekCoachWords(paragraph: kept, grade: nil)
            }
            guard card.week == patterns.lastWeekBuilt else { return nil }
            let context = PhoneTierContext(journal: journal, settings: settings, navigator: app.navigator)
            let id = turnID(uid: journal.uid, week: card.week)
            guard let reply = await words(for: figures, coach: coach, context: context, turnId: id) else { return nil }
            // Its verdict is the card's own headline again.
            patterns.keep(words: reply.text, for: card.week, journal)
            return WeekCoachWords(paragraph: reply.text, grade: nil)
        }
    }

    /// One id per person and week, so a second open of the same week's card on the same day is not charged again.
    static func turnID(uid: String, week: DayKey) -> String {
        let digest = Array(SHA256.hash(data: Data("weekRead|\(uid)|\(week.text)".utf8)))
        let hex = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4), hex.dropFirst(16).prefix(4)]
        return (parts.map(String.init) + [String(hex.dropFirst(20))]).joined(separator: "-")
    }
}

extension WeekFiguresSent {
    /// A card's figures as `parts.week` takes them, habits numbered as the context card numbers them. Nil for a week
    /// with no habit line. Calls are not sent: a guess is a range and the wire takes one number.
    @MainActor init?(_ card: WeeklyCard, journal: JournalModel, days: JournalDays, skipped: Set<DayKey>) {
        var rows: [Habit] = []
        for line in [card.headline].compactMap({ $0 }) + card.others {
            guard let index = journal.habits.firstIndex(where: { $0.id == line.habitID }) else { continue }
            let logged = (0..<7).count { days.total(line.habitID, on: card.week.adding(days: $0)) > 0 }
            let urges = line.urges.map { (total: String($0.total), passed: String($0.passed)) }
            rows.append(
                Habit(
                    n: index + 1, total: Self.amount(line.total), usual: line.usual.map(WeekWords.usual),
                    entries: String(line.entries), days: String(logged), urges: urges))
        }
        guard !rows.isEmpty else { return nil }
        week = card.week
        habits = Array(rows.prefix(30))
        training = card.training.map {
            (done: String($0.done), planned: String($0.planned), weeksInARow: String($0.weeksInARow))
        }
        self.skipped = Array(skipped.filter { $0 < card.week && $0.monday == $0 }.sorted().suffix(8))
    }

    /// Digits only, at most two places, no locale: the server's amount pattern.
    static func amount(_ x: Double) -> String {
        let clamped = min(max(x, 0), 9_999_999)
        let rounded = (clamped * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }
}
