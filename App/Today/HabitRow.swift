import Kit
import Store
import SwiftUI

/// One habit on Today: mark, name, the day's count, +1.
struct HabitRow: View {
    let habit: Habit
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var lit = false

    init(habit: Habit) { self.habit = habit }

    var body: some View {
        let count = journal.count(of: habit.id, on: journal.day)
        let slot = journal.slot(of: habit.id)
        // Siblings, not nested: the +1 keeps a hit area apart from the row's.
        HStack(spacing: Space.m) {
            Button { navigator.open(.habit(id: habit.id)) } label: {
                AdaptiveRow(spacing: Space.s) {
                    HStack(spacing: 14) {
                        HabitDot(slot: slot, diameter: 12)
                        Text(habit.name).type(TypeScale.bodyL).fontWeight(.semibold)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(journal.number(count))
                        .type(TypeScale.monoL)
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: count))
                }
                .frame(minHeight: Sizes.hitTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(habit.name), \(journal.amountWords(count, of: habit))")
            .accessibilityAddTraits(.isButton)
            // Past AX1 the label outgrows the fixed circle; the large content viewer shows it full size.
            RoundButton("+1", says: "Log one \(habit.name)") { Task { await journal.logOne(habit) } }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityShowsLargeContentViewer { Text("+1") }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .background {
            RoundedRectangle(cornerRadius: look.corner(Radius.tile))
                .fill(look.habitFill(slot: slot).opacity(lit ? 0.22 : 0))
                .padding(.horizontal, -Space.s)
        }
        .changes(on: count, Curves.enter, milliseconds: Durations.tallyRoll)
        .onChange(of: journal.flash) { _, flash in
            guard flash?.habitID == habit.id else { return }
            withAnimation(look.change(milliseconds: 120)) { lit = true }
            Task {
                try? await Task.sleep(for: .milliseconds(Durations.tallyRoll))
                withAnimation(look.change(Curves.exit, milliseconds: Durations.fadeThrough)) { lit = false }
            }
        }
    }
}
