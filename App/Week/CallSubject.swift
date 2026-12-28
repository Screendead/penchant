import Engine
import Kit
import Store
import SwiftUI

/// What a week's guess is of: a habit, or the training sessions done.
struct CallSubject: Identifiable, Hashable {
    let id: String
    let name: String
    /// Its colour's place; nil for the sessions, which take none.
    let slot: Int?
    /// "How many glasses of wine?"
    let question: String
    let one: String
    let other: String

    func unit(_ n: Double) -> String { n == 1 ? one : other }

    @MainActor func amount(_ n: Double, _ journal: JournalModel) -> String { "\(journal.number(n)) \(unit(n))" }

    @MainActor init(_ habit: Habit, _ journal: JournalModel) {
        id = habit.id
        name = habit.name
        slot = journal.slot(of: habit.id)
        question = CallItWords.question(habit)
        one = habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue
        other = habit.unitLabel ?? habit.unit.rawValue + "s"
    }

    private init(sessions name: String) {
        id = CallGuess.sessions
        self.name = name
        slot = nil
        question = "How many training sessions?"
        one = "session"
        other = "sessions"
    }

    static let sessions = CallSubject(sessions: "Training sessions")

    /// Every habit in use, oldest first, then the sessions where there is a plan to train to.
    @MainActor static func all(_ journal: JournalModel) -> [CallSubject] {
        journal.activeHabits.map { CallSubject($0, journal) } + (journal.trainingProfile == nil ? [] : [.sessions])
    }

    /// Nil once the habit is gone.
    @MainActor static func of(_ id: String, _ journal: JournalModel) -> CallSubject? {
        id == CallGuess.sessions ? .sessions : journal.habit(id).map { CallSubject($0, journal) }
    }
}

/// A subject's mark: the habit's bead, or an empty ring for the sessions.
struct CallMark: View {
    let subject: CallSubject
    @Environment(\.look) private var look

    var body: some View {
        if let slot = subject.slot {
            HabitDot(slot: slot)
        } else {
            look.dot.stroke(look.palette.text.color, lineWidth: 1.5).frame(width: 12, height: 12).accessibilityHidden(true)
        }
    }
}

/// This week's guesses beside what each has come to so far, and the way to make or change them.
struct ThisWeeksGuess: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns
    /// The sessions done this week.
    @State private var sessions = 0

    var body: some View {
        let monday = journal.today.monday
        let guesses = patterns.calls.first { $0.week == monday.text }?.guesses ?? []
        let made = CallSubject.all(journal).compactMap { s in guesses.first { $0.habitID == s.id }.map { (s, $0) } }
        VStack(alignment: .leading, spacing: 0) {
            PatternsHeading("This week\u{2019}s guess")
            RowCard {
                ForEach(made, id: \.0.id) { subject, guess in
                    HStack(spacing: Space.s) {
                        CallMark(subject: subject)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(subject.name).type(TypeScale.cardRow)
                            Text(CallItWords.guess(guess, subject)).type(TypeScale.bodyS, .muted)
                        }
                        Spacer(minLength: Space.s)
                        Text("\(journal.number(soFar(subject, monday))) so far").type(TypeScale.monoM, .muted)
                    }
                    .padding(.vertical, Space.s)
                    .frame(minHeight: Sizes.cardRow)
                    .accessibilityElement(children: .combine)
                }
                if !CallSubject.all(journal).isEmpty {
                    LinkRow(made.isEmpty ? "Guess this week" : "Change your guess") {
                        navigator.start(.week(monday.adding(days: -7), at: .guess))
                    }
                }
            }
            .padding(.top, Space.xs)
        }
        .task(id: journal.wholeRevision) {
            guard journal.trainingProfile != nil else { return }
            sessions = WeekReads.sessionsDone(await journal.everySessionLog()).count { $0.monday == monday }
        }
    }

    /// Counted in evenings, as the week's card counts it.
    private func soFar(_ subject: CallSubject, _ monday: DayKey) -> Double {
        subject.id == CallGuess.sessions
            ? Double(sessions) : CallIt.total(subject.id, week: monday, journal: journal.derived.calendarDays.value)
    }
}

/// How one subject's guesses have gone: the last twelve guessed weeks drawn, then what they say.
struct CallScoreCard: View {
    let subject: CallSubject
    /// Finished weeks with a guess, oldest first.
    let weeks: [ScoredCall]
    /// The line under the name: how last week's went.
    var latest: String?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let score = CallIt.score(weeks)
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.xs) {
                CallMark(subject: subject)
                Text(subject.name).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
            }
            if let latest { Text(latest).type(TypeScale.body) }
            // Empty on the Sunday evening of a first guess: its week is not finished.
            if !weeks.isEmpty {
                GuessChart(weeks: Array(weeks.suffix(12)), slot: subject.slot)
                Text(CallItWords.weeks(weeks, journal)).type(TypeScale.bodyS, .muted)
                Text(CallItWords.verdict(score, subject, journal)).type(TypeScale.body)
            }
            if score.late > 0 { Text("\(score.late) guessed after Wednesday").type(TypeScale.bodyS, .muted) }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
    }
}

/// Week by week, oldest at the left: the range as a bar, the best guess across it, and what the week came to as a dot,
/// filled inside the range and hollow outside it.
struct GuessChart: View {
    let weeks: [ScoredCall]
    let slot: Int?
    @Environment(\.look) private var look

    private static let dot: CGFloat = 4.5

    var body: some View {
        let ink = slot.map(look.habitInk(slot:)) ?? look.palette.muted.color
        let full = look.palette.text.color, ground = look.palette.surface.color, corner = look.corner(4)
        // The span of what is shown, a step either side: narrow ranges stay readable, and zero need not be on it.
        let least = max(0, (weeks.map { min(Double($0.low), $0.total) }.min() ?? 0) - 1)
        let span = max(2, (weeks.map { max(Double($0.high), $0.total) }.max() ?? 0) + 1 - least)
        Canvas { context, box in
            let edge = Self.dot + 2
            func y(_ v: Double) -> CGFloat { box.height - edge - (box.height - 2 * edge) * CGFloat((v - least) / span) }
            let pitch = box.width / CGFloat(max(weeks.count, 8)), wide = min(18, pitch * 0.5)
            for (i, w) in weeks.enumerated() {
                let x = pitch * (CGFloat(i) + 0.5), foot = y(Double(w.low)), top = y(Double(w.high))
                let bar = CGRect(x: x - wide / 2, y: min(top, foot - 4), width: wide, height: max(foot, top + 4) - min(top, foot - 4))
                context.fill(Path(roundedRect: bar, cornerRadius: corner), with: .color(ink.opacity(0.4)))
                context.stroke(
                    Path { $0.move(to: CGPoint(x: x - wide / 2, y: y(w.best))); $0.addLine(to: CGPoint(x: x + wide / 2, y: y(w.best))) },
                    with: .color(ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                func ring(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y(w.total) - r, width: 2 * r, height: 2 * r)) }
                context.fill(ring(Self.dot + 1.5), with: .color(ground))
                if w.held {
                    context.fill(ring(Self.dot), with: .color(full))
                } else {
                    context.stroke(ring(Self.dot - 0.75), with: .color(full), lineWidth: 1.5)
                }
            }
        }
        .frame(height: 104)
        .accessibilityElement()
        .accessibilityLabel(
            weeks.map { "Guessed \(CallItWords.range(low: $0.low, high: $0.high)), was \(Comparison.number($0.total))" }.joined(separator: "; "))
    }
}

/// Every subject's guesses so far, in Look back.
struct GuessHistory: View {
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @State private var days: JournalDays?

    var body: some View {
        let known = Set(patterns.calls.flatMap { $0.guesses.map(\.habitID) })
        let subjects = (journal.habits.map { CallSubject($0, journal) } + [.sessions]).filter { known.contains($0.id) }
        let scored = days.map { days in
            subjects.map { ($0, CallIt.scored($0.id, calls: patterns.calls, journal: days, today: journal.today)) }.filter { !$0.1.isEmpty }
        } ?? []
        VStack(alignment: .leading, spacing: 0) {
            if !scored.isEmpty {
                PatternsHeading("How your guesses went")
                VStack(spacing: Space.xs) { ForEach(scored, id: \.0.id) { CallScoreCard(subject: $0, weeks: $1) } }.padding(.top, Space.xs)
            }
        }
        .task(id: [patterns.calls.count, journal.wholeRevision]) {
            guard let first = patterns.calls.compactMap({ DayKey(parsing: $0.week) }).min() else { return days = nil }
            days = await WeekReads.callDays(from: first, journal: journal)
        }
    }
}
