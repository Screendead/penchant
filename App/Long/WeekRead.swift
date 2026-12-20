import CoachPhone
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
    var patterns: [String] = []
    /// Mondays of earlier weeks never graded: the app was not opened.
    var skipped: [DayKey] = []

    static func == (a: WeekFiguresSent, b: WeekFiguresSent) -> Bool {
        a.week == b.week && a.habits == b.habits && a.calls == b.calls && a.patterns == b.patterns && a.skipped == b.skipped
            && a.training?.done == b.training?.done && a.training?.planned == b.training?.planned
            && a.training?.weeksInARow == b.training?.weeksInARow
    }

    var areas: Set<CoachArea> {
        var out: Set<CoachArea> = [.habits]
        if training != nil { out.insert(.training) }
        if !patterns.isEmpty { out.insert(.findings) }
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
            "patterns": .array(patterns.map(WireValue.string)), "skipped": .array(skipped.map { .string($0.text) }),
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
        out += patterns
        return out
    }
}

enum WeekRead {
    /// The week's words, or nil: no consent for these figures, a failed or stopped turn, or words that fail the
    /// digits check. The turn is charged only when it ends with words.
    @MainActor static func words(
        for figures: WeekFiguresSent, coach: CoachCenter, context: PhoneTierContext, turn: LongTurn = LongTurn(.week)
    ) async -> WeekReply? {
        guard await coach.gate(needs: figures.areas) == .open else { return nil }
        let part = AttachedPart(.habits, figures.wire, count: "\(figures.habits.count) habits' week")
        guard let outcome = await turn.run(coach: coach, context: context, parts: ["week": part]), outcome.reason == .ok,
            let reply = WeekReply(outcome.reply), reply.passes(sent: figures.sent)
        else { return nil }
        return reply
    }
}
