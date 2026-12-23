import Engine
import Kit
import Store
import SwiftUI

/// The weekly card: the week, training if chosen, last week's guess, this week's guess, done. Opened from the
/// strip's "Your week is ready", from Look back, and at `.guess` from Call it's Need. The figures are made on this
/// phone and stand without the coach; the coach's paragraph is a row one step in, and its grade is on the training page, when it has written them.
struct WeekFlow: View {
    enum Step: Int, Hashable, CaseIterable { case week, training, lastGuess, guess, done }

    /// A page one step in from the week or training page; Back returns to it.
    enum Detail: Hashable { case triggers, mood, words }

    let week: DayKey
    @State var step: Step
    @State private var detail: Detail?
    /// The card over the journal before the week's window: nil until read.
    @State private var read: WeeklyCard?
    @State private var words: WeekCoachWords?
    private let forcedSkipped: Bool?
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.weekWords) private var wordsSource

    /// `detail`, `words` and `skipped` are for renders; otherwise the coach's words come from `\.weekWords` and the
    /// skipped mark from the week file.
    init(week: DayKey, step: Step = .week, detail: Detail? = nil, words: WeekCoachWords? = nil, skipped: Bool? = nil) {
        self.week = week
        _step = State(initialValue: step)
        _detail = State(initialValue: detail)
        _words = State(initialValue: words)
        forcedSkipped = skipped
    }

    /// Until the read lands: the live window's entries, enough for the latest week.
    private var card: WeeklyCard {
        read ?? WeeklyCard(week: week, journal: WeekReads.days(journal.entries, journal: journal), urges: WeekReads.urges(journal.urges))
    }

    /// Call it's pages belong to the latest week only; an older card from Look back has no guess to make.
    private var latest: Bool { week >= (patterns.lastWeekBuilt ?? week) }

    private var steps: [Step] {
        Step.allCases.filter { s in
            switch s {
            case .training: journal.chosen.contains(.training)
            case .lastGuess, .guess: latest
            case .week, .done: true
            }
        }
    }

    private struct Shown: Hashable {
        let step: Step
        let detail: Detail?
    }

    private var index: Int { steps.firstIndex(of: step) ?? 0 }

    private func next() {
        if index + 1 < steps.count { step = steps[index + 1] } else { navigator.endFlow() }
    }

    private func back() { if index > 0 { step = steps[index - 1] } }

    var body: some View {
        let card = card
        let close = FlowAction("Close") { navigator.endFlow() }
        FlowSteps(Shown(step: steps.contains(step) ? step : .week, detail: detail)) { shown in
            let index = steps.firstIndex(of: shown.step) ?? 0
            if let detail = shown.detail {
                WeekDetailPage(detail: detail, card: card, words: words, week: week, page: index, of: steps.count) {
                    self.detail = nil
                }
            } else {
                switch shown.step {
                case .week:
                    WeekPage(card: card, words: words, week: week, page: index, of: steps.count, close: close, next: next) {
                        detail = $0
                    }
                case .training:
                    TrainingWeekPage(
                        training: card.training, skipped: card.skipped, grade: grade, page: index, of: steps.count,
                        back: back, close: close, next: next)
                case .lastGuess:
                    CallItLastWeekPage(week: week, page: index, of: steps.count, back: back, skip: { step = .done }, next: next)
                case .guess:
                    CallItGuessPage(week: week, headline: card.headline, page: index, of: steps.count, back: back, close: close, next: next)
                case .done:
                    FlowPage(
                        WeekWords.done(called: called), page: index, of: steps.count, centered: true, back: back,
                        primary: FlowAction("Done") { navigator.endFlow() })
                }
            }
        }
        .onAppear { patterns.opened(week: week, journal) }
        .task(id: week) { await load() }
    }

    /// The coach's grade for the week: from its words, else as the coach state keeps it.
    private var grade: String? {
        if let written = words?.grade { return written }
        let key: String = week.text
        let verdicts: [CoachState.VerdictRecord] = journal.coachState.verdicts
        return verdicts.first(where: { $0.week == key })?.grade.rawValue
    }

    /// A guess made for the week after this one.
    private var called: Bool {
        let next = week.adding(days: 7).text
        return patterns.calls.contains { $0.week == next && !$0.guesses.isEmpty }
    }

    private func load() async {
        let mark = forcedSkipped ?? patterns.skipped(week: week)
        let figures = await WeekReads.card(week, journal: journal, skipped: mark)
        read = figures
        if words == nil { words = await wordsSource(figures) }
    }
}

/// The coach's words on a week: its paragraph, and its grade while it runs the plan. Either is nil until written.
struct WeekCoachWords: Hashable, Sendable {
    var paragraph: String?
    var grade: String?
}

extension EnvironmentValues {
    /// The coach's words for a figures card. The coach's weekly call is set here at the root; without it, none.
    @Entry var weekWords: @MainActor @Sendable (WeeklyCard) async -> WeekCoachWords? = { _ in nil }
}

/// 1: the week. The headline habit, its two numbers and its last seven weeks; the others in one quiet line.
private struct WeekPage: View {
    let card: WeeklyCard
    let words: WeekCoachWords?
    let week: DayKey
    let page: Int
    let of: Int
    let close: FlowAction
    let next: () -> Void
    let open: (WeekFlow.Detail) -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let others: [String] = card.others.filter { $0.total > 0 || $0.usual ?? 0 > 0 }.map { WeekWords.line($0, journal: journal) }
        let lines: [WeeklyCard.HabitLine] = (card.headline.map { [$0] } ?? []) + card.others
        let hasTriggers = lines.contains { !$0.triggers.isEmpty }
        FlowPage(
            WeekWords.headline(card.headline, journal: journal), eyebrow: "Your week · \(WeekWords.span(week, journal: journal))",
            page: page, of: of, leave: close, primary: FlowAction("Next", action: next)
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if let line = card.headline {
                    if let usual = line.usual { Chip("Usually \(Comparison.number(usual))") }
                    WeekBars(weeks: card.weeks, slot: journal.slot(of: line.habitID)).padding(.top, Space.l)
                    if let urges = line.urges?.line { Text(urges).type(TypeScale.body, .muted).padding(.top, Space.m) }
                }
                if !others.isEmpty {
                    Text(others.joined(separator: "\n")).type(TypeScale.body, .muted).padding(.top, Space.l)
                }
                VStack(alignment: .leading, spacing: 0) {
                    if hasTriggers { LinkRow("What was going on") { open(.triggers) } }
                    if !card.moods.isEmpty { LinkRow("Mood", value: WeekWords.moodLead(card.moods)) { open(.mood) } }
                    if words?.paragraph != nil { LinkRow("Your coach") { open(.words) } }
                }
                .padding(.top, Space.l)
            }
        }
    }
}

/// The headline habit's totals for the six weeks before and this one; this week in the habit's colour.
private struct WeekBars: View {
    let weeks: [Double]
    let slot: Int
    @Environment(\.look) private var look

    private static let height: CGFloat = 96

    var body: some View {
        let top = max(weeks.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { i, value in
                let now = i == weeks.count - 1
                Rectangle()
                    .fill(now ? look.habitFill(slot: slot) : look.palette.muted.color.opacity(0.35))
                    .frame(maxWidth: .infinity)
                    .frame(height: max(2, CGFloat(value / top) * Self.height))
            }
        }
        .frame(height: Self.height, alignment: .bottom)
        .accessibilityElement()
        .accessibilityLabel("The last 7 weeks: \(weeks.map { Comparison.number($0) }.joined(separator: ", "))")
    }
}

/// 2: training. Counts, never a score; the coach's grade under them.
private struct TrainingWeekPage: View {
    let training: WeeklyCard.Training?
    let skipped: Bool
    let grade: String?
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let next: () -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        FlowPage(
            WeekWords.sessions(training), eyebrow: "Training", page: page, of: of, back: back, leave: close,
            primary: FlowAction("Next", action: next)
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if let training, training.planned > 0 {
                    DayMarks(
                        marks: (0..<training.planned).map { $0 < training.done ? .done : .missed }, letters: []
                    )
                    .frame(maxWidth: CGFloat(training.planned) * 44, alignment: .leading)
                    .padding(.bottom, Space.l)
                }
                let chips = WeekWords.trainingChips(training)
                if !chips.isEmpty {
                    AdaptiveRow(spacing: Space.s) { ForEach(chips, id: \.self) { Chip($0) } }
                }
                if let grade {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text(grade).type(TypeScale.countXL)
                        Text("from your coach").type(TypeScale.bodyL, .muted)
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.top, Space.xl)
                } else if skipped && (journal.coachState.takenOverAtMs != nil || !journal.coachState.verdicts.isEmpty) {
                    Text("No grade. The app wasn't opened that week.").type(TypeScale.body, .muted).padding(.top, Space.l)
                }
            }
        }
    }
}

/// A page one step in: what was going on by habit, the week's mood words, or the coach's paragraph.
private struct WeekDetailPage: View {
    let detail: WeekFlow.Detail
    let card: WeeklyCard
    let words: WeekCoachWords?
    let week: DayKey
    let page: Int
    let of: Int
    let back: () -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let span = WeekWords.span(week, journal: journal)
        switch detail {
        case .triggers:
            FlowPage("What was going on", eyebrow: span, page: page, of: of, back: back) {
                VStack(alignment: .leading, spacing: Space.xl) {
                    ForEach((card.headline.map { [$0] } ?? []) + card.others, id: \.habitID) { line in
                        if !line.triggers.isEmpty, let habit = journal.habit(line.habitID) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(habit.name).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
                                ForEach(line.triggers.prefix(5), id: \.label) { t in
                                    WeekFigureRow(
                                        t.label, WeekWords.times(t.entries), share: Double(t.entries) / Double(max(line.triggers.map(\.entries).max() ?? 1, 1)),
                                        slot: journal.slot(of: line.habitID))
                                }
                            }
                        }
                    }
                }
            }
        case .mood:
            FlowPage("Mood", eyebrow: span, page: page, of: of, back: back) {
                VStack(alignment: .leading, spacing: 0) {
                    let most = Double(max(card.moods.map(\.logs).max() ?? 1, 1))
                    ForEach(card.moods, id: \.word) { m in WeekFigureRow(m.word, WeekWords.times(m.logs), share: Double(m.logs) / most) }
                }
            }
        case .words:
            FlowPage("Your coach", eyebrow: span, page: page, of: of, back: back) {
                Text(words?.paragraph ?? "").type(TypeScale.bodyL)
            }
        }
    }
}

/// A label and its count over a bar set against the most in its list.
private struct WeekFigureRow: View {
    let title: String
    let value: String
    let share: Double
    let slot: Int?
    @Environment(\.look) private var look

    init(_ title: String, _ value: String, share: Double, slot: Int? = nil) {
        self.title = title
        self.value = value
        self.share = share
        self.slot = slot
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            AdaptiveRow(spacing: Space.s) {
                Text(title).type(TypeScale.body)
                Spacer(minLength: 0)
                Text(value).type(TypeScale.body, .muted)
            }
            ShareBar(share: share, ink: slot.map(look.habitInk(slot:)))
        }
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

enum WeekWords {
    /// "30 Nov to 6 Dec".
    @MainActor static func span(_ week: DayKey, journal: JournalModel) -> String {
        "\(journal.dayWords(week)) to \(journal.dayWords(week.adding(days: 6)))"
    }

    /// "11 glasses of Wine".
    @MainActor static func headline(_ line: WeeklyCard.HabitLine?, journal: JournalModel) -> String {
        guard let line, let habit = journal.habit(line.habitID) else { return "Nothing logged" }
        return phrase(line.total, habit, journal: journal)
    }

    /// "11 glasses of Wine", "25 vapes".
    @MainActor static func phrase(_ amount: Double, _ habit: Habit, journal: JournalModel) -> String {
        amountPhrase(journal.number(amount), unit: journal.unitWord(amount, of: habit), name: habit.name)
    }

    /// "16 cups of Coffee. Usually 17."
    @MainActor static func line(_ line: WeeklyCard.HabitLine, journal: JournalModel) -> String {
        guard let habit = journal.habit(line.habitID) else { return "" }
        let usual = line.usual.map { " Usually \(Comparison.number($0))." } ?? ""
        return "\(phrase(line.total, habit, journal: journal)).\(usual)"
    }

    /// "Anxious, content": the week's two most named mood words.
    static func moodLead(_ moods: [WeeklyCard.MoodCount]) -> String {
        moods.prefix(2).map(\.word).joined(separator: ", ")
    }

    /// "2 of 3 sessions".
    static func sessions(_ t: WeeklyCard.Training?) -> String {
        guard let t else { return "No sessions planned" }
        return "\(t.done) of \(t.planned) \(t.planned == 1 ? "session" : "sessions")"
    }

    /// "1 owed", "4 weeks in a row".
    static func trainingChips(_ t: WeeklyCard.Training?) -> [String] {
        guard let t else { return [] }
        var chips: [String] = []
        if t.owed > 0 { chips.append("\(t.owed) owed") }
        if t.weeksInARow > 0 { chips.append(t.weeksInARow == 1 ? "1 week in a row" : "\(t.weeksInARow) weeks in a row") }
        return chips
    }

    static func times(_ n: Int) -> String { n == 1 ? "Once" : "\(n) times" }

    static func done(called: Bool) -> String { called ? "Called." : "That was your week." }
}
