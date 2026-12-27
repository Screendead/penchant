import Engine
import Kit
import Store
import SwiftUI

/// How the guesses for `week` went, each with the weeks before it. The weekly card shows it only when there was one.
struct CallItLastWeekPage: View {
    let week: DayKey
    /// Nil until read: the live window holds last week, not every week scored.
    let days: JournalDays?
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let on: FlowAction
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        let held = days ?? patterns.input(journal).journal
        let guesses = (patterns.calls.first { $0.week == week.text }?.guesses ?? []).compactMap { g in CallSubject.of(g.habitID, journal).map { ($0, g) } }
        let right = guesses.count { s, g in
            let total = CallIt.total(s.id, week: week, journal: held)
            return Double(g.low) <= total && total <= Double(g.high)
        }
        FlowPage(
            guesses.count == 1 ? CallItWords.outcome(guesses[0].1, total: CallIt.total(guesses[0].0.id, week: week, journal: held), journal: journal)
                : guesses.isEmpty ? "Last week\u{2019}s guess" : "Right about \(right) of \(guesses.count)",
            eyebrow: "Call it · last week", page: page, of: of, back: back, leave: close, primary: on
        ) {
            if let days {
                VStack(spacing: Space.xs) {
                    ForEach(guesses, id: \.0.id) { subject, guess in
                        CallScoreCard(
                            subject: subject, weeks: CallIt.scored(subject.id, calls: patterns.calls, journal: days, today: journal.today),
                            latest: guesses.count == 1 ? nil : CallItWords.outcome(guess, total: CallIt.total(subject.id, week: week, journal: days), journal: journal))
                    }
                }
            }
        }
    }
}

/// Call it's guess for the week now running, for one habit or the sessions. Until a first guess has been made it offers
/// the practice round over the 8 weeks before.
struct CallItGuessPage: View {
    let subject: CallSubject
    /// Nil until read: the live window starts part-way through the first practice week.
    let days: JournalDays?
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let next: () -> Void
    var shownHeld: RangeLine.Held?
    @State private var practising = false
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        let open = journal.today.monday, id = subject.id
        let held = days ?? patterns.input(journal).journal
        let made = patterns.calls.first { $0.week == open.text }?.guesses.first { $0.habitID == id }
        let top = max(CallIt.lineTop(id, journal: held, today: journal.today), made?.high ?? 0)
        let range = made.map { CallRange(low: $0.low, high: $0.high, mid: $0.mid, top: top) }
            ?? CallIt.startRange(id, week: open, journal: held, top: top)
        let mark = CallIt.total(id, week: open.adding(days: -7), journal: held)
        if practising, let days {
            CallItPractice(
                subject: subject, days: days, today: journal.today, page: page, of: of, back: { practising = false },
                leave: close, done: { practising = false })
        } else {
            CallItGuess(
                subject: subject, week: open, initial: range, made: made != nil, ready: days != nil, mark: mark, page: page, of: of, back: back, close: close,
                practise: days != nil && patterns.calls.isEmpty ? { practising = true } : nil,
                next: next, shownHeld: shownHeld
            )
            .id(days == nil)
        }
    }
}

private struct CallItGuess: View {
    let subject: CallSubject
    let week: DayKey
    let made: Bool
    /// The weeks the range starts from are read; until then it can still move under the finger.
    let ready: Bool
    let mark: Double
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let practise: (() -> Void)?
    let next: () -> Void
    let shownHeld: RangeLine.Held?
    @State private var range: CallRange
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    init(subject: CallSubject, week: DayKey, initial: CallRange, made: Bool, ready: Bool, mark: Double, page: Int, of: Int, back: @escaping () -> Void,
         close: FlowAction, practise: (() -> Void)?, next: @escaping () -> Void, shownHeld: RangeLine.Held?) {
        self.subject = subject
        self.week = week
        self.made = made
        self.ready = ready
        self.mark = mark
        self.page = page
        self.of = of
        self.back = back
        self.close = close
        self.practise = practise
        self.next = next
        self.shownHeld = shownHeld
        _range = State(initialValue: initial)
    }

    var body: some View {
        FlowPage(
            subject.question, eyebrow: "Call it · this week", page: page, of: of, back: back, leave: close,
            primary: FlowAction("Call it", enabled: ready && !saving, action: save),
            secondary: FlowAction(made ? "Leave it as it is" : "Skip", enabled: !saving, action: next)
        ) {
            VStack(spacing: Space.xl) {
                GuessField(range: $range, mark: mark, subject: subject, shownHeld: shownHeld)
                if let practise { QuietButton("Practise on the last 8 weeks", action: practise) }
            }
        }
    }

    private func save() {
        saving = true
        let guess = CallGuess(habitID: subject.id, low: range.low, high: range.high, mid: range.mid, madeOn: journal.today)
        Task {
            let landed = await patterns.guess(guess, week: week)
            saving = false
            if landed { next() }
        }
    }
}

enum CallItWords {
    /// "How many glasses of wine?"; "How many vapes?" where the habit is what it is counted in.
    static func question(_ habit: Habit) -> String {
        if let counted = habit.countedAs { return "How many \(counted)?" }
        return "How many \((habit.unitLabel ?? habit.unit.rawValue + "s").lowercased()) of \(habit.name.lowercased())?"
    }

    /// "8 to 10", or "9" when both ends sit on one number.
    static func range(low: Int, high: Int) -> String { low == high ? "\(low)" : "\(low) to \(high)" }

    /// "8 to 10 glasses, best guess 9".
    static func guess(_ g: CallGuess, _ subject: CallSubject) -> String {
        "\(range(low: g.low, high: g.high)) \(subject.unit(Double(g.high)))" + (g.mid.map { g.low == g.high ? "" : ", best guess \($0)" } ?? "")
    }

    /// "You guessed 8 to 10. It was 11."
    @MainActor static func outcome(_ guess: CallGuess, total: Double, journal: JournalModel) -> String {
        "You guessed \(range(low: guess.low, high: guess.high)). It was \(journal.number(total))."
    }

    /// "7 weeks, 9 Nov to 27 Dec".
    @MainActor static func weeks(_ weeks: [ScoredCall], _ journal: JournalModel) -> String {
        guard let first = weeks.first?.week, let last = weeks.last?.week else { return "" }
        return weeks.count == 1
            ? "Week of \(journal.chartDay(first))"
            : "\(weeks.count) weeks, \(journal.chartDay(first)) to \(journal.chartDay(last.adding(days: 6)))"
    }

    /// The lean, and how often the ranges held, once there are weeks enough to say either.
    @MainActor static func verdict(_ score: CallScore, _ subject: CallSubject, _ journal: JournalModel) -> String {
        let right = "Right in \(score.held) of \(score.scored) \(score.scored == 1 ? "week" : "weeks")."
        guard score.scored >= CallIt.leanFromWeeks else { return right }
        return "\(right) \(lean(score, subject, journal) ?? "No steady lean yet.")"
    }

    /// "You guess about 2 glasses low: low in 5 of 7 weeks." Nil until there is a steady lean.
    @MainActor static func lean(_ score: CallScore, _ subject: CallSubject, _ journal: JournalModel) -> String? {
        guard let lean = score.lean else { return nil }
        let size = abs(score.meanError)
        let shown = size >= 2 ? size.rounded() : (size * 10).rounded() / 10
        let side = lean == .low ? "low" : "high"
        return "You guess about \(subject.amount(shown, journal)) \(side): \(side) in \(score.leaningWeeks) of \(score.scored) weeks."
    }
}
