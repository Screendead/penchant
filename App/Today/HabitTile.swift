import Kit
import Store
import SwiftUI

/// Every habit, two across; one habit alone, and each at the accessibility text sizes, takes the full width.
struct HabitTiles: View {
    let habits: [Habit]
    @Environment(\.dynamicTypeSize) private var size

    static let gap: CGFloat = Space.xs

    var body: some View {
        let across = habits.count == 1 || size.isAccessibilitySize ? 1 : 2
        VStack(spacing: Self.gap) {
            ForEach(Array(stride(from: 0, to: habits.count, by: across)), id: \.self) { start in
                HStack(spacing: Self.gap) {
                    ForEach(habits[start..<min(start + across, habits.count)], id: \.id) { habit in
                        HabitTile(habit: habit, roomy: habits.count <= 4)
                    }
                    if habits.count % across != 0 && start + across > habits.count { Color.clear.frame(height: 1) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// One habit on Today: mark, name, the day's count with its unit, +1. The tile opens the habit; holding +1 opens
/// the amount and time.
struct HabitTile: View {
    let habit: Habit
    let roomy: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var lit = false

    var body: some View {
        let count = journal.count(of: habit.id, on: journal.day)
        let slot = journal.slot(of: habit.id)
        let none = count == 0
        // Siblings, not nested: the +1 keeps a hit area apart from the tile's.
        HStack(spacing: Space.xxs) {
            Button { navigator.open(.habit(id: habit.id)) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Space.xs) {
                        HabitDot(slot: slot, diameter: 10).opacity(none ? 0.4 : 1)
                        name(none ? .muted : .text)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs - 2) {
                        Text(journal.number((count * 100).rounded() / 100))
                            .foregroundStyle(none ? look.color(.muted) : look.habitInk(slot: slot))
                            .type(TypeScale.monoL)
                            .fontWeight(.bold)
                            .contentTransition(.numericText(value: count))
                        Text(journal.unitWord(count, of: habit)).type(TypeScale.bodyS, .muted)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                .padding(.leading, Space.m - 2)
                .padding(.vertical, roomy ? Space.s : Space.xxs)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(habit.name), \(journal.amountWords(count, of: habit))")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("today.row.\(habit.name)")
            if !habit.locked {
                TapOrHold {
                    Task { await journal.logOne(habit) }
                } hold: {
                    navigator.start(.logHabit(id: habit.id, day: journal.day))
                } label: { act in
                    RoundButton("+1", says: "Log one \(habit.name)", action: act)
                }
                .padding(.trailing, Space.xs)
            }
        }
        .background(look.habitFill(slot: slot).opacity(lit ? 0.22 : 0), in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        .card(.tile)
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

    /// One line at the row size while it fits, else smaller: two lines for several words, one for one.
    private func name(_ ink: Ink) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(habit.name).type(TypeScale.rowTitle, ink).lineLimit(1).fixedSize()
            Text(habit.name).type(TypeScale.label, ink).lineLimit(1).fixedSize()
            Text(habit.name).type(TypeScale.bodyS, ink).fontWeight(.semibold).lineLimit(habit.name.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.7).multilineTextAlignment(.leading)
        }
    }
}

/// A button that also answers a hold; the lift after a hold is not a tap.
struct TapOrHold<Label: View>: View {
    let tap: () -> Void
    let hold: () -> Void
    @ViewBuilder let label: (@escaping () -> Void) -> Label
    @Environment(Navigator.self) private var navigator
    @State private var held = false

    var body: some View {
        label { if held { held = false } else { tap() } }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: Double(Durations.holdForAmount) / 1000).onEnded { _ in
                    held = true
                    hold()
                }
            )
            .haptic(.pageTurn, trigger: held)
            // A finger that slid off after the hold never lifts on the button. Only once the flow closes: it opens
            // with the finger still down.
            .onChange(of: navigator.flow == nil) { _, closed in if closed { held = false } }
            .accessibilityAction(named: "Amount and time", hold)
    }
}
