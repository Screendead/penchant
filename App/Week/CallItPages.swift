import Engine
import Kit
import Store
import SwiftUI

/// How the guess for `week` went, with the running score. The weekly card shows it only when there was one.
struct CallItLastWeekPage: View {
    let week: DayKey
    /// Nil until read: the live window holds last week, not every week scored.
    let days: JournalDays?
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let next: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        let held = days ?? patterns.input(journal).journal
        if let guess = patterns.calls.first(where: { $0.week == week.text })?.guesses.first, let habit = journal.habit(guess.habitID) {
            FlowPage(
                CallItWords.outcome(guess, total: CallIt.total(habit.id, week: week, journal: held), journal: journal),
                eyebrow: "Call it · last week", page: page, of: of, back: back, leave: close,
                primary: FlowAction("Guess this week", action: next)
            ) {
                if let days {
                    CallItScoreLines(score: CallIt.score(habit.id, calls: patterns.calls, journal: days, today: journal.today), habit: habit)
                }
            }
        } else {
            // The habit guessed at is gone.
            FlowPage(
                "Last week's guess", eyebrow: "Call it · last week", page: page, of: of, back: back, leave: close,
                primary: FlowAction("Guess this week", action: next))
        }
    }
}

/// Call it's guess for the week now running, for the weekly card's headline habit, or the oldest one when the week
/// had nothing logged. Until a first guess has been made it offers the practice round over the 8 weeks before.
struct CallItGuessPage: View {
    let week: DayKey
    /// Nil until read: the live window starts part-way through the first practice week.
    let days: JournalDays?
    let headline: WeeklyCard.HabitLine?
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let next: () -> Void
    let shownHeld: RangeLine.Held?
    @State private var practising = false
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    init(week: DayKey, days: JournalDays?, headline: WeeklyCard.HabitLine?, page: Int, of: Int, back: @escaping () -> Void, close: FlowAction,
         next: @escaping () -> Void, shownHeld: RangeLine.Held? = nil) {
        self.week = week
        self.days = days
        self.headline = headline
        self.page = page
        self.of = of
        self.back = back
        self.close = close
        self.next = next
        self.shownHeld = shownHeld
    }

    var body: some View {
        let open = journal.today.monday
        if let id = headline?.habitID ?? journal.activeHabits.first?.id, let habit = journal.habit(id) {
            let held = days ?? patterns.input(journal).journal
            let made = patterns.calls.first { $0.week == open.text }?.guesses.first { $0.habitID == id }
            let top = max(CallIt.lineTop(id, journal: held, today: journal.today), made?.high ?? 0)
            let range = made.map { CallRange(low: $0.low, high: $0.high, top: top) }
                ?? CallIt.startRange(id, week: open, journal: held, top: top)
            let mark = CallIt.total(id, week: open.adding(days: -7), journal: held)
            if practising, let days {
                CallItPractice(
                    habit: habit, days: days, today: journal.today, page: page, of: of, back: { practising = false },
                    leave: close, done: { practising = false })
            } else {
                CallItGuess(
                    habit: habit, week: open, initial: range, mark: mark, page: page, of: of, back: back, close: close,
                    practise: days != nil && patterns.calls.isEmpty ? FlowAction("Practise on the last 8 weeks") { practising = true } : nil,
                    next: next, shownHeld: shownHeld
                )
                .id(days == nil)
            }
        } else {
            FlowPage(
                "Nothing to guess yet", eyebrow: "Call it · this week", page: page, of: of, back: back, leave: close,
                primary: FlowAction("Next", action: next))
        }
    }
}

private struct CallItGuess: View {
    let habit: Habit
    let week: DayKey
    let mark: Double
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let practise: FlowAction?
    let next: () -> Void
    let shownHeld: RangeLine.Held?
    @State private var range: CallRange
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    init(habit: Habit, week: DayKey, initial: CallRange, mark: Double, page: Int, of: Int, back: @escaping () -> Void,
         close: FlowAction, practise: FlowAction?, next: @escaping () -> Void, shownHeld: RangeLine.Held?) {
        self.habit = habit
        self.week = week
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
            CallItWords.question(habit), eyebrow: "Call it · this week", page: page, of: of, back: back, leave: close,
            primary: FlowAction("Call it", enabled: !saving, action: save), secondary: practise
        ) {
            GuessField(range: $range, mark: mark, habit: habit, shownHeld: shownHeld)
        }
    }

    private func save() {
        saving = true
        let guess = CallGuess(habitID: habit.id, low: range.low, high: range.high, madeOn: journal.today)
        Task {
            let landed = await patterns.guess(guess, week: week)
            saving = false
            if landed { next() }
        }
    }
}

/// How often the ranges held, the guesses made after Wednesday, and a steady lean once there is one.
struct CallItScoreLines: View {
    let score: CallScore
    let habit: Habit
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if score.scored > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s) { ForEach(chips, id: \.self) { Chip($0) } }
                    VStack(alignment: .leading, spacing: Space.s) { ForEach(chips, id: \.self) { Chip($0) } }
                }
            }
            if let lean = CallItWords.lean(score, habit: habit, journal: journal) {
                Text(lean).type(TypeScale.bodyL).padding(.top, Space.s)
            }
        }
    }

    private var chips: [String] {
        var words = ["Right in \(score.held) of \(score.scored) \(score.scored == 1 ? "week" : "weeks")"]
        if score.late > 0 { words.append("\(score.late) guessed after Wednesday") }
        return words
    }
}

enum CallItWords {
    /// "How many glasses of wine?"; "How many vapes?" where the habit is what it is counted in.
    static func question(_ habit: Habit) -> String {
        let name = habit.name.lowercased()
        let units = (habit.unitLabel ?? habit.unit.rawValue + "s").lowercased()
        let same = [units, (habit.unitSingular ?? "").lowercased()].contains { $0 == name || $0 == name + "s" }
        return same ? "How many \(units)?" : "How many \(units) of \(name)?"
    }

    /// "How many glasses of wine?"
    @MainActor static func question(_ line: WeeklyCard.HabitLine?, journal: JournalModel) -> String {
        guard let line, let habit = journal.habit(line.habitID) else { return "How many this week?" }
        return question(habit)
    }

    /// "8 to 10", or "9" when both ends sit on one number.
    static func range(low: Int, high: Int) -> String { low == high ? "\(low)" : "\(low) to \(high)" }

    /// "glasses", "glass": the habit's unit for `count`.
    static func unit(_ count: Int, of habit: Habit) -> String {
        let one = habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue
        return count == 1 ? one : habit.unitLabel ?? habit.unit.rawValue + "s"
    }

    /// "You guessed 8 to 10. It was 11."
    @MainActor static func outcome(_ guess: CallGuess, total: Double, journal: JournalModel) -> String {
        "You guessed \(range(low: guess.low, high: guess.high)). It was \(journal.number(total))."
    }

    /// "You guess about 2 glasses low: low in 5 of 7 weeks." Nil until there is a steady lean.
    @MainActor static func lean(_ score: CallScore, habit: Habit, journal: JournalModel) -> String? {
        guard let lean = score.lean else { return nil }
        let size = abs(score.meanError)
        let shown = size >= 2 ? size.rounded() : (size * 10).rounded() / 10
        let side = lean == .low ? "low" : "high"
        return "You guess about \(journal.amountWords(shown, of: habit)) \(side): \(side) in \(score.leaningWeeks) of \(score.scored) weeks."
    }
}
