import Engine
import Kit
import Store
import SwiftUI

/// The weekly card: the week, training if chosen, last week's guess, this week's guess, done. Opened from the
/// strip's "Your week is ready", from Look back, and at `.guess` from Call it's Need. The figures are made on this
/// phone and stand without the coach.
struct WeekFlow: View {
    enum Step: Int, Hashable, CaseIterable { case week, training, lastGuess, guess, done }

    let week: DayKey
    @State var step: Step
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    init(week: DayKey, step: Step = .week) {
        self.week = week
        _step = State(initialValue: step)
    }

    private var card: WeeklyCard { WeeklyCard(week: week, journal: patterns.input(journal).journal) }
    private var steps: [Step] { Step.allCases.filter { $0 != .training || journal.chosen.contains(.training) } }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }

    private func next() {
        if index + 1 < steps.count { step = steps[index + 1] } else { navigator.endFlow() }
    }

    private func back() { if index > 0 { step = steps[index - 1] } }

    var body: some View {
        let card = card
        let close = FlowAction("Close") { navigator.endFlow() }
        Group {
            switch step {
            case .week:
                FlowPage(
                    WeekWords.headline(card.headline, journal: journal), eyebrow: "Your week · \(WeekWords.span(week, journal: journal))",
                    page: index, of: steps.count, leave: close, primary: FlowAction("Next", action: next)
                ) {
                    if let usual = card.headline?.usual { Chip("Usually \(Comparison.number(usual))") }
                    if let urges = card.headline?.urges?.line { Text(urges).type(TypeScale.body, .muted).padding(.top, Space.s) }
                    VStack(alignment: .leading, spacing: Space.xs) {
                        ForEach(card.others, id: \.habitID) { Text(WeekWords.line($0, journal: journal)).type(TypeScale.body, .muted) }
                    }
                    .padding(.top, Space.l)
                }
            case .training:
                FlowPage("Training", page: index, of: steps.count, back: back, leave: close, primary: FlowAction("Next", action: next))
            case .lastGuess:
                FlowPage(
                    "No guess last week", eyebrow: "Call it · last week", page: index, of: steps.count, back: back,
                    leave: FlowAction("Skip the game") { step = .done }, primary: FlowAction("Guess this week", action: next))
            case .guess:
                FlowPage(
                    WeekWords.question(card.headline, journal: journal), eyebrow: "Call it · this week", page: index,
                    of: steps.count, back: back, leave: close, primary: FlowAction("Call it", enabled: false) {})
            case .done:
                FlowPage("Done", page: index, of: steps.count, centered: true, back: back, primary: FlowAction("Done") { navigator.endFlow() })
            }
        }
        .onAppear { patterns.opened(week: week) }
    }
}

enum WeekWords {
    /// "30 Nov to 6 Dec".
    @MainActor static func span(_ week: DayKey, journal: JournalModel) -> String {
        "\(journal.dayWords(week)) to \(journal.dayWords(week.adding(days: 6)))"
    }

    /// "Wine: 11 glasses".
    @MainActor static func headline(_ line: WeeklyCard.HabitLine?, journal: JournalModel) -> String {
        guard let line, let habit = journal.habit(line.habitID) else { return "Nothing logged" }
        return "\(habit.name): \(journal.amountWords(line.total, of: habit))"
    }

    /// "Coffee: 16 cups. Usually 17."
    @MainActor static func line(_ line: WeeklyCard.HabitLine, journal: JournalModel) -> String {
        guard let habit = journal.habit(line.habitID) else { return "" }
        let usual = line.usual.map { " Usually \(Comparison.number($0))." } ?? ""
        return "\(habit.name): \(journal.amountWords(line.total, of: habit)).\(usual)"
    }

    /// "How many glasses of wine?"
    @MainActor static func question(_ line: WeeklyCard.HabitLine?, journal: JournalModel) -> String {
        guard let line, let habit = journal.habit(line.habitID) else { return "How many this week?" }
        return "How many \(habit.unitLabel ?? habit.unit.rawValue + "s") of \(habit.name.lowercased())?"
    }
}
