import Actions
import Kit
import Store
import SwiftUI

/// "What does it count as?", asked once of a saved food and changed on its page: the habits, how much of it is one, whether it
/// is their usual, and whether the coach may see each one.
struct FoodCountsFlow: View {
    enum Step: Hashable { case habits, size, usual, coach }

    let food: String
    /// The meal just logged, which takes the answer too.
    var mealID: String? = nil
    /// The habit that led here, ticked the first time.
    var tapped: String? = nil
    var back: (() -> Void)? = nil
    var done: (() -> Void)? = nil

    @State private var step = Step.habits
    /// How many of each habit one is, by habit; one is what the first of them takes.
    @State private var amounts: [String: Double] = [:]
    @State private var one: Double = 100
    @State private var usual: Set<String> = []
    @State private var unshared: Set<String> = []
    @State private var asked: CountsAnswer?
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    private var saved: CoachState.Food? { journal.coachState.food(named: food) }
    private var habits: [Habit] { journal.activeHabits.filter { !$0.locked } }
    private var chosen: [Habit] { habits.filter { amounts[$0.id] != nil } }
    private var leave: FlowAction { FlowAction("Close") { close() } }

    private func close() { if let done { done() } else { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .habits: habitsPage
            case .size: sizePage
            case .usual: switches("Is it your usual?", on: { usual.contains($0) }, set: { usual.formSymmetricDifference([$0]) }) { habit in
                journal.usual(of: habit).flatMap { $0.food.name == saved?.name ? nil : "Now \($0.food.name)" }
            }
            case .coach: switches("May your coach see each one?", on: { !unshared.contains($0) }, set: { unshared.formSymmetricDifference([$0]) }) { _ in nil }
            }
        }
        .onAppear(perform: open)
    }

    private func open() {
        guard asked == nil, let saved else { return }
        let now = CountsAnswer(journal.coachState, saved, fit: FoodCounting.ticked(saved, habits, tapped: tapped))
        let first = now.habits.first?.amount ?? 1
        amounts = Dictionary(now.habits.map { ($0.habit, $0.amount / first) }, uniquingKeysWith: { a, _ in a })
        one = now.size / first
        usual = now.usual
        unshared = now.unshared
        asked = now
    }

    @ViewBuilder private var habitsPage: some View {
        if let saved {
            let full = chosen.count >= FoodCounting.most
            FlowPage(
                "What does it count as?", eyebrow: saved.name, back: back, leave: leave,
                primary: FlowAction(chosen.isEmpty ? "None of these" : "Save", enabled: !saving) { Task { await save() } }
            ) {
                VStack(spacing: Space.xl) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(habits, id: \.id) { habit in
                            let on = amounts[habit.id] != nil
                            ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id), selected: on) { toggle(habit.id) }
                                .disabled(full && !on)
                                .opacity(full && !on ? 0.45 : 1)
                        }
                    }
                    if !chosen.isEmpty {
                        RowCard {
                            LinkRow(chosen.count == 1 ? "One \(journal.unitWord(1, of: chosen[0]))" : "One", value: "\(journal.number(one)) \(saved.unit.rawValue)") { step = .size }
                            LinkRow("Your usual", value: named { usual.contains($0) }) { step = .usual }
                            LinkRow("Your coach sees each one", value: named { !unshared.contains($0) }) { step = .coach }
                        }
                    }
                }
                .changes(on: amounts.keys.sorted())
            }
        } else {
            FlowPage("That food isn't saved any more.", leave: leave)
        }
    }

    /// "Yes", "No", or the habits it is so for.
    private func named(_ on: (String) -> Bool) -> String {
        let yes = chosen.filter { on($0.id) }
        return yes.isEmpty ? "No" : yes.count == chosen.count ? "Yes" : yes.map(\.name).joined(separator: ", ")
    }

    private func toggle(_ id: String) {
        if amounts.removeValue(forKey: id) != nil {
            usual.remove(id)
        } else {
            amounts[id] = 1
            if asked?.usual.contains(id) == true { usual.insert(id) }
        }
    }

    private var sizePage: some View {
        FlowPage(
            chosen.count == 1 ? "How much of it is one \(journal.unitWord(1, of: chosen[0]))?" : "How much of it is one?", back: { step = .habits }, leave: leave,
            primary: FlowAction("Done") { step = .habits }
        ) {
            AmountStepper(value: $one, unit: saved?.unit.rawValue ?? "g", in: 1...max(2000, one), step: 5, text: { journal.number($0) })
        }
    }

    private func switches(_ title: String, on: @escaping (String) -> Bool, set: @escaping (String) -> Void, value: @escaping (String) -> String?) -> some View {
        FlowPage(title, back: { step = .habits }, leave: leave, primary: FlowAction("Done") { step = .habits }) {
            RowCard {
                ForEach(chosen, id: \.id) { habit in
                    SwitchRow(habit.name, value: value(habit.id), on: Binding(get: { on(habit.id) }, set: { _ in set(habit.id) }))
                }
            }
        }
    }

    private func save() async {
        guard var answer = asked else { return }
        saving = true
        defer { saving = false }
        answer.size = one
        answer.habits = chosen.map { CoachState.HabitAmount(habit: $0.id, amount: ItemCount.kept(amounts[$0.id] ?? 1)) }
        answer.usual = usual
        answer.unshared = unshared
        if await journal.run(FoodCountsAs.self, .init(food: food, answer, mealId: mealID))?.outcome == .applied { close() }
    }
}
