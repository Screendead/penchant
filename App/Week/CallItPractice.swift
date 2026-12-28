import Engine
import Kit
import Store
import SwiftUI

/// The practice round: the 8 finished weeks before this one, oldest first, each guessed with its total hidden and
/// then shown, and a first score at the end. Practice guesses are scored here and kept nowhere.
struct CallItPractice: View {
    let subject: CallSubject
    let days: JournalDays
    let today: DayKey
    let page: Int
    let of: Int
    let back: () -> Void
    let leave: FlowAction
    let done: () -> Void
    @State private var results: [ScoredCall]
    @State private var revealed: Bool
    @State private var range: CallRange
    @Environment(JournalModel.self) private var journal

    private var weeks: [DayKey] { CallIt.practice(today: today) }

    /// `results` and `revealed` start a render part-way through.
    init(
        subject: CallSubject, days: JournalDays, today: DayKey, page: Int, of: Int, back: @escaping () -> Void, leave: FlowAction,
        done: @escaping () -> Void, results: [ScoredCall] = [], revealed: Bool = false
    ) {
        self.subject = subject
        self.days = days
        self.today = today
        self.page = page
        self.of = of
        self.back = back
        self.leave = leave
        self.done = done
        _results = State(initialValue: results)
        _revealed = State(initialValue: revealed)
        let index = revealed ? results.count - 1 : results.count
        _range = State(initialValue: Self.start(subject, days: days, today: today, index: index, shown: revealed ? results.last : nil))
    }

    private static func start(_ subject: CallSubject, days: JournalDays, today: DayKey, index: Int, shown: ScoredCall?) -> CallRange {
        let top = CallIt.lineTop(subject.id, journal: days, today: today)
        if let shown { return CallRange(low: shown.low, high: shown.high, mid: Int(shown.best), top: top) }
        let weeks = CallIt.practice(today: today)
        guard weeks.indices.contains(index) else { return CallRange(low: 0, high: 0, top: top) }
        return CallIt.startRange(subject.id, week: weeks[index], journal: days, top: top)
    }

    var body: some View {
        let index = revealed ? results.count - 1 : results.count
        if weeks.indices.contains(index) {
            let week = weeks[index]
            let total = CallIt.total(subject.id, week: week, journal: days)
            let eyebrow = "Practice · \(WeekWords.span(week, journal: journal))"
            if revealed, let last = results.last {
                let lastWeek = index == weeks.count - 1
                FlowPage(
                    CallItWords.outcome(CallGuess(habitID: subject.id, low: last.low, high: last.high, mid: Int(last.best), madeOn: week), total: total, journal: journal),
                    eyebrow: eyebrow, page: page, of: of, back: back, leave: leave,
                    primary: FlowAction(lastWeek ? "See the score" : "Next week", action: advance)
                ) {
                    GuessField(range: $range, mark: total, subject: subject).disabled(true)
                }
            } else {
                let before = CallIt.total(subject.id, week: week.adding(days: -7), journal: days)
                FlowPage(
                    subject.question, eyebrow: eyebrow, page: page, of: of, back: back, leave: leave,
                    primary: FlowAction("Call it") { call(total: total) }
                ) {
                    GuessField(range: $range, mark: before, subject: subject)
                }
            }
        } else {
            let score = CallIt.score(results)
            FlowPage(
                "Right in \(score.held) of \(score.scored) weeks", eyebrow: "Practice", page: page, of: of, back: back,
                leave: leave, primary: FlowAction("Guess this week", action: done)
            ) {
                if let lean = CallItWords.lean(score, subject, journal) {
                    Text(lean).type(TypeScale.bodyL)
                }
            }
        }
    }

    private func call(total: Double) {
        results.append(ScoredCall(low: range.low, high: range.high, best: Double(range.mid), total: total))
        revealed = true
    }

    private func advance() {
        revealed = false
        range = Self.start(subject, days: days, today: today, index: results.count, shown: nil)
    }
}

/// Call it's own render cases, beside the week owner's `week-lastGuess` and `week-guess`, which draw an empty
/// model: a scored history with a lean, the guess mid-drag, and the practice round's three kinds of page.
enum CallItRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("week-callit-scored", seed: .longHistory) { journal in
                lastWeek(journal).environment(scored(journal))
            },
            RenderCase("week-callit-guess", seed: .longHistory) { journal in
                guess(journal, held: nil).environment(scored(journal))
            },
            RenderCase("week-callit-guess-dragging", seed: .longHistory) { journal in
                guess(journal, held: .end(.high)).environment(scored(journal))
            },
            RenderCase("week-callit-practice", seed: .longHistory) { journal in
                practice(journal, results: 0, revealed: false)
            },
            RenderCase("week-callit-practice-shown", seed: .longHistory) { journal in
                practice(journal, results: 3, revealed: true)
            },
            RenderCase("week-callit-practice-score", seed: .longHistory) { journal in
                practice(journal, results: 8, revealed: false)
            },
        ]
    }

    @MainActor private static func lastWeek(_ journal: JournalModel) -> some View {
        CallItLastWeekPage(
            week: journal.today.monday.adding(days: -7), days: WeekReads.days(journal.entries, journal: journal), page: 1, of: 3, back: {}, close: FlowAction("Close") {},
            on: FlowAction("Guess this week") {})
    }

    @MainActor private static func guess(_ journal: JournalModel, held: RangeLine.Held?) -> some View {
        CallItGuessPage(
            subject: CallSubject(journal.activeHabits.first!, journal), days: WeekReads.days(journal.entries, journal: journal), page: 2, of: 3, back: {}, close: FlowAction("Close") {},
            next: {}, shownHeld: held)
    }

    /// Six weeks guessed for the first habit, most a little under what came, the oldest made on a Friday.
    @MainActor private static func scored(_ journal: JournalModel) -> PatternsModel {
        let model = PatternsModel(report: nil)
        guard let habit = journal.activeHabits.first else { return model }
        let days = model.input(journal).journal
        let calls = (1...6).map { n -> WeekCalls in
            let monday = journal.today.monday.adding(days: -7 * n)
            let total = Int(CallIt.total(habit.id, week: monday, journal: days))
            let low = n == 3 ? max(0, total - 1) : max(0, total - 4)
            let high = n == 3 ? total + 1 : max(low, total - 2)
            return WeekCalls(week: monday, guesses: [CallGuess(habitID: habit.id, low: low, high: high, mid: n % 2 == 0 ? low : (low + high) / 2, madeOn: monday.adding(days: n == 6 ? 4 : 0))])
        }
        return PatternsModel(report: nil, calls: calls)
    }

    @MainActor private static func practice(_ journal: JournalModel, results count: Int, revealed: Bool) -> some View {
        let model = PatternsModel(report: nil)
        let days = model.input(journal).journal
        let habit = journal.activeHabits.first!
        let weeks = CallIt.practice(today: journal.today).prefix(count)
        let results = weeks.enumerated().map { k, week -> ScoredCall in
            let total = Int(CallIt.total(habit.id, week: week, journal: days))
            if k % 3 == 0 { return ScoredCall(low: max(0, total - 1), high: total + 2, total: Double(total)) }
            return ScoredCall(low: max(0, total - 3), high: max(0, total - 1), total: Double(total))
        }
        return CallItPractice(
            subject: CallSubject(habit, journal), days: days, today: journal.today, page: 2, of: 3, back: {}, leave: FlowAction("Close") {},
            done: {}, results: Array(results), revealed: revealed
        )
        .environment(model)
    }
}
