import Actions
import Kit
import Store
import SwiftUI

/// Days missed: pick up to seven of the last 14, say what each held, and save them all with one Undo. Their times are
/// guesses, so they are marked as caught up and time-of-day patterns leave them out.
struct EarlierDaysFlow: View {
    private enum Step: Hashable { case days, day(Int) }

    static let back = 14, most = 7
    @State private var step = Step.days
    @State private var picked: Set<DayKey> = []
    /// How many of each habit, by day.
    @State private var counts: [DayKey: [String: Double]] = [:]
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    private var habits: [Habit] { journal.activeHabits.filter { !$0.locked } }
    private var days: [DayKey] { picked.sorted() }
    private var total: Int { counts.values.flatMap(\.values).filter { $0 > 0 }.count }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .days: daysPage
            case .day(let n): if days.indices.contains(n) { dayPage(n) }
            }
        }
    }

    private var daysPage: some View {
        FlowPage("Which days?", leave: leave, primary: FlowAction("Next", enabled: !picked.isEmpty) { step = .day(0) }) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 2), spacing: Space.xs) {
                ForEach(1...Self.back, id: \.self) { n in
                    let day = journal.today.adding(days: -n), on = picked.contains(day), logged = journal.entries(on: day)
                    Button {
                        if on { picked.remove(day) } else { picked.insert(day) }
                    } label: {
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(journal.nearDayWords(day).capitalizedFirst).type(TypeScale.label)
                            HStack(spacing: Space.xxs) {
                                if logged.isEmpty { Text("Nothing logged").type(TypeScale.bodyS, .muted) }
                                ForEach(Array(Set(logged.map { journal.slot(of: $0.viceID) })).sorted().prefix(8), id: \.self) {
                                    HabitDot(slot: $0, diameter: 8)
                                }
                            }
                        }
                        .padding(Space.m)
                        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SkinPress(.choiceRow))
                    .card(.tile)
                    .overlay {
                        if on { RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(look.palette.accent.color, lineWidth: 3) }
                    }
                    .disabled(!on && picked.count >= Self.most)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func dayPage(_ n: Int) -> some View {
        let day = days[n], last = n == days.count - 1
        return FlowPage(
            journal.longDayWords(day), page: n, of: days.count, back: { step = n == 0 ? .days : .day(n - 1) }, leave: leave,
            primary: last
                ? FlowAction(total == 1 ? "Log 1 entry" : "Log \(total) entries", enabled: total > 0 && !saving) { Task { await save() } }
                : FlowAction("Next") { step = .day(n + 1) }
        ) {
            VStack(spacing: Space.xs) {
                ForEach(habits, id: \.id) { habit in
                    let already = journal.count(of: habit.id, on: day), more = counts[day]?[habit.id] ?? 0
                    HStack(spacing: Space.s) {
                        HabitDot(slot: journal.slot(of: habit.id))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(habit.name).type(TypeScale.rowTitle)
                            if already > 0 { Text("\(journal.amountWords(already, of: habit)) logged").type(TypeScale.bodyS, .muted) }
                        }
                        Spacer(minLength: 0)
                        if more > 0 { RoundButton("\u{2212}1", says: "One \(habit.name) less") { counts[day, default: [:]][habit.id] = max(more - 1, 0) } }
                        Text(journal.number(more)).type(TypeScale.monoL, more > 0 ? .text : .muted).frame(minWidth: 32)
                            .contentTransition(.numericText(value: more))
                        RoundButton("+1", says: "One more \(habit.name)") { counts[day, default: [:]][habit.id] = more + 1 }
                    }
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.xs)
                    .card(.tile)
                }
            }
            .changes(on: counts)
        }
    }

    /// Each habit's count is one entry at noon of its day, or later where the day had not got so far.
    private func save() async {
        saving = true
        defer { saving = false }
        var undo: [UndoToken] = [], made = 0
        for day in days {
            for habit in habits {
                guard let n = counts[day]?[habit.id], n > 0 else { continue }
                var ctx = journal.context(via: .caughtUp)
                ctx.farAboveUsual = { _, _ in false }
                let input = EntryLog.Input(habitId: habit.id, quantity: n, at: journal.time(12 * 60, on: day))
                guard let receipt = try? await journal.runner.run(EntryLog.self, input, ctx: ctx, confirmed: true) else { continue }
                guard receipt.outcome == .applied else {
                    journal.say(receipt.words)
                    continue
                }
                made += 1
                counts[day]?[habit.id] = 0
                journal.refreshWhole(receipt.refs)
                if let token = receipt.undo { undo.append(token) }
            }
        }
        if let last = undo.popLast() {
            journal.show(
                UndoOffer(
                    id: UUID().uuidString, words: made == 1 ? "Logged 1 entry." : "Logged \(made) entries.", token: last, refused: false,
                    before: undo.reversed()))
        }
        if total == 0 { navigator.endFlow() }
    }
}
