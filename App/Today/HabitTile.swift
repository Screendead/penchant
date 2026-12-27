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

/// One habit on Today, reading the journal for its face: every entry logged tells all the tiles, and only the one whose
/// figures changed is drawn and measured again.
struct HabitTile: View {
    let habit: Habit
    let roomy: Bool
    @Environment(JournalModel.self) private var journal

    var body: some View {
        TileFace(
            habit: habit, count: journal.count(of: habit.id, on: journal.day), slot: journal.slot(of: habit.id), roomy: roomy,
            against: journal.lineTotal(habit, on: journal.day),
            flash: journal.flash.flatMap { $0.habitID == habit.id ? $0 : nil }
        ).equatable()
    }
}

/// Mark, name, the day's count with its unit, +1. The tile opens the habit; holding +1 opens the amount and time.
private struct TileFace: View, Equatable {
    let habit: Habit
    let count: Double
    let slot: Int
    let roomy: Bool
    /// The total its line is read against; nil with no line set.
    let against: Double?
    let flash: Flash?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @Environment(\.look) private var look
    @State private var lit = false
    /// Where the +1 is in the window: the bead it logs flies from there.
    @State private var place = CGPoint.zero

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.habit == b.habit && a.count == b.count && a.slot == b.slot && a.roomy == b.roomy && a.against == b.against && a.flash == b.flash
    }

    var body: some View {
        let none = count == 0
        // Siblings, not nested: the +1 keeps a hit area apart from the tile's.
        HStack(spacing: Space.xxs) {
            Button { navigator.open(.habit(id: habit.id)) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Space.xs) {
                        HabitDot(slot: slot, diameter: 10).opacity(none ? 0.4 : 1)
                        TileName(name: habit.name, ink: none ? .muted : .text)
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
                    if let line = habit.line, let against { LineBar(line: line, total: against, slot: slot) }
                }
                .padding(.leading, Space.m - 2)
                .padding(.vertical, roomy ? Space.s : Space.xxs)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.card))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(habit.name), \(journal.amountWords(count, of: habit))" + (habit.line.flatMap { line in against.map { ", \(journal.lineWords(line, total: $0))" } } ?? ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("today.row.\(habit.name)")
            if !habit.locked {
                TapOrHold {
                    Task { await navigator.askMoodInPassing(after: await journal.logOne(habit, from: place), of: habit.id, in: journal, settings: settings) }
                } hold: {
                    navigator.start(.logHabit(id: habit.id, day: journal.day))
                } label: { act in
                    RoundButton("+1", says: "Log one \(habit.name)", action: act)
                }
                .padding(.trailing, Space.xs)
                .onGeometryChange(for: CGPoint.self, of: { CGPoint(x: $0.frame(in: .global).midX, y: $0.frame(in: .global).midY) }) { place = $0 }
            }
        }
        .background(look.habitFill(slot: slot).opacity(lit ? 0.22 : 0), in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        .card(.tile)
        .changes(on: count, Curves.enter, milliseconds: Durations.tallyRoll)
        .onChange(of: flash) { _, flash in
            guard flash != nil else { return }
            withAnimation(look.change(milliseconds: 120)) { lit = true }
            Task {
                try? await Task.sleep(for: .milliseconds(Durations.tallyRoll))
                withAnimation(look.change(Curves.exit, milliseconds: Durations.fadeThrough)) { lit = false }
            }
        }
    }
}

/// "3 of 4 a day" over a track with a tick at the line. The line sits three quarters along until the total passes the
/// track's end; past the line the fill runs on in the same colour.
private struct LineBar: View {
    let line: HabitLine
    let total: Double
    let slot: Int
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let end = max(line.amount * 4 / 3, total, 0.01)
        VStack(alignment: .leading, spacing: 2) {
            Text(journal.lineWords(line, total: total)).type(TypeScale.monoS, .muted).lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { space in
                let w = space.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(look.palette.line.color).frame(height: 4)
                    Capsule().fill(look.habitFill(slot: slot).opacity(0.8)).frame(width: w * min(total / end, 1), height: 4)
                    look.palette.text.color.opacity(0.7).frame(width: 2, height: 10).offset(x: w * line.amount / end - 1)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 10)
        }
        .padding(.trailing, Space.xs)
        .accessibilityHidden(true)
    }
}

extension JournalModel {
    /// What a habit's line is read against on `day`: that day's total, or the last 7 days' for a weekly one.
    func lineTotal(_ habit: Habit, on day: DayKey) -> Double? {
        guard let line = habit.line else { return nil }
        guard line.period == .week else { return count(of: habit.id, on: day) }
        return (0..<7).reduce(0) { $0 + count(of: habit.id, on: day.adding(days: -$1)) }
    }

    /// "3 of 4 a day", "9 of 14 in 7 days".
    func lineWords(_ line: HabitLine, total: Double) -> String {
        "\(number(total)) of \(number(line.amount)) \(line.period == .week ? "in 7 days" : "a day")"
    }
}

/// One line at the row size while it fits, else smaller: two lines for several words, one for one. Its own view: trying
/// the sizes costs more than the rest of the tile, and a new count changes none of them.
private struct TileName: View {
    let name: String
    let ink: Ink

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name).type(TypeScale.rowTitle, ink).lineLimit(1).fixedSize()
            Text(name).type(TypeScale.label, ink).lineLimit(1).fixedSize()
            Text(name).type(TypeScale.bodyS, ink).fontWeight(.semibold).lineLimit(name.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.7).multilineTextAlignment(.leading)
        }
        .measuredOnce()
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
