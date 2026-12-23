import Actions
import Kit
import Store
import SwiftUI

/// "Your line": the amount a day or a week the person sets for a habit.
struct HabitLineFlow: View {
    let habitID: String
    /// Back to the page it was opened from, where it is one page of the habit's.
    let back: (() -> Void)?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    @State private var page: Int
    @State private var period: LinePeriod?
    @State private var amount: Double = 2
    @State private var filled = false
    @State private var saving = false

    /// `page` is for renders of the second page.
    init(habitID: String, page: Int = 0, back: (() -> Void)? = nil) {
        self.habitID = habitID
        self.back = back
        _page = State(initialValue: page)
    }

    private var habit: Habit? { journal.habit(habitID) }

    var body: some View {
        FlowSteps(page) { page in
            if page == 0 { periodPage } else { amountPage }
        }
        .onAppear(perform: fill)
    }

    private var periodPage: some View {
        FlowPage(
            "A line for each day, or each week?", page: 0, of: 2, back: back,
            leave: FlowAction("Close") { navigator.endFlow() }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Each day", selected: period == .day) { pick(.day) }
                ChoiceRow("Each week", selected: period == .week) { pick(.week) }
            }
        }
    }

    private var amountPage: some View {
        let per = period ?? .day
        let unit = habit.map { journal.unitWord(amount, of: $0) } ?? ""
        let locale = journal.locale
        return FlowPage(
            "How many \(habit.map { journal.unitWord(2, of: $0) } ?? "") a \(per.rawValue)?", page: 1, of: 2,
            back: { page = 0 },
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Set the line", enabled: !saving) { Task { await save(amount) } },
            secondary: habit?.line == nil ? nil : FlowAction("No line", enabled: !saving) { Task { await save(nil) } }
        ) {
            AmountStepper(value: $amount, unit: unit, in: range) {
                $0.formatted(.number.precision(.fractionLength(0...3)).locale(locale))
            }
                .padding(.top, Space.xxl)
        }
    }

    /// Wide enough for any line already set.
    private var range: ClosedRange<Double> {
        let top: Double = period == .week ? 999 : 99
        return 1...max(top, habit?.line?.amount ?? 0)
    }

    private func pick(_ choice: LinePeriod) {
        if let line = habit?.line, line.period == choice {
            amount = line.amount
        } else if period != choice {
            amount = choice == .week ? 10 : 2
        }
        period = choice
        page = 1
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        if let line = habit?.line {
            period = line.period
            amount = line.amount
        }
    }

    private func save(_ amount: Double?) async {
        saving = true
        defer { saving = false }
        let receipt = await journal.run(
            HabitSetLine.self,
            .init(habitId: habitID, amount: amount, period: amount == nil ? nil : (period ?? .day).rawValue),
            confirmed: true)
        if receipt?.outcome == .applied { if let back { back() } else { navigator.endFlow() } }
    }
}
