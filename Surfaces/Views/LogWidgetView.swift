import AppIntents
import Kit
import SwiftUI
import WidgetKit
import Wire

/// The Log widget's face. Small: one habit as a round button. Medium: that button and two rows. Large: that
/// button and seven rows. A tap logs one; for 5 s the same place offers Undo, and for 5 minutes "What was going
/// on?" opens the entry in the app.
struct LogWidgetView: View {
    enum Size { case small, medium, large }

    let snapshot: WidgetSnapshot?
    let state: SurfaceState?
    var chosen: [String] = []
    let size: Size
    let now: Date

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .surfaceLook(state)
    }

    @ViewBuilder private var content: some View {
        if let snapshot, snapshot.uid != nil {
            let habits = HabitEntity.shownHabits(in: snapshot, chosen: chosen, count: size.count)
            if let hero = habits.first {
                face(hero: tally(hero, snapshot), rest: habits.dropFirst().map { tally($0, snapshot) })
            } else {
                WidgetMessage("Add a habit in Penchant to log it here.")
            }
        } else {
            WidgetMessage("Open Penchant to log from here.")
        }
    }

    @ViewBuilder private func face(hero: LogTally, rest: [LogTally]) -> some View {
        switch size {
        case .small:
            VStack(alignment: .leading, spacing: Space.xxs) {
                TallyName(tally: hero, style: TypeScale.label)
                HeroButton(tally: hero, undo: undo(hero)).frame(maxWidth: .infinity, maxHeight: .infinity)
                noteLink
            }
        case .medium:
            HStack(spacing: Space.m) {
                HeroButton(tally: hero, undo: undo(hero))
                VStack(alignment: .leading, spacing: Space.xs) {
                    TallyName(tally: hero, style: TypeScale.rowTitle)
                    ForEach(rest) { TallyRow(tally: $0, undo: undo($0)) }
                    Spacer(minLength: 0)
                    noteLink
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        case .large:
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.m) {
                    HeroButton(tally: hero, undo: undo(hero)).frame(height: 116)
                    TallyName(tally: hero, style: TypeScale.displayM)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: Space.xs), GridItem(.flexible(), spacing: Space.xs)],
                    spacing: Space.xs
                ) {
                    ForEach(rest) { TallyRow(tally: $0, undo: undo($0)) }
                }
                Spacer(minLength: 0)
                noteLink
            }
        }
    }

    /// Only a log of a habit this widget shows offers Undo or the note.
    private var shownLog: LastLog? {
        guard let last = state?.lastLog, let snapshot,
            HabitEntity.shownHabits(in: snapshot, chosen: chosen, count: size.count).contains(where: { $0.id == last.habitId })
        else { return nil }
        return last
    }

    private func undo(_ tally: LogTally) -> LastLog? {
        guard let last = shownLog, last.habitId == tally.id, last.canUndo(at: now) else { return nil }
        return last
    }

    @ViewBuilder private var noteLink: some View {
        if let last = shownLog, last.canAddNote(at: now) {
            Link(destination: SurfaceLink.entryNote(entryID: last.requestId).url) {
                Text("What was going on?").type(TypeScale.label, .accent).lineLimit(1).minimumScaleFactor(0.8)
            }
            .accessibilityLabel("Say what was going on, in Penchant")
        }
    }

    private func tally(_ habit: WidgetSnapshot.Habit, _ snapshot: WidgetSnapshot) -> LogTally {
        let index = snapshot.days.firstIndex(of: wireDayKey(now, .current))
        return LogTally(habit: habit, today: index.map { habit.week.indices.contains($0) ? habit.week[$0] : 0 } ?? 0)
    }
}

extension LogWidgetView.Size {
    var count: Int {
        switch self {
        case .small: 1
        case .medium: 3
        case .large: 8
        }
    }

    init(_ family: WidgetFamily) {
        switch family {
        case .systemSmall: self = .small
        case .systemMedium: self = .medium
        default: self = .large
        }
    }
}

/// A shown habit and its amount today.
struct LogTally: Identifiable {
    let habit: WidgetSnapshot.Habit
    let today: Double

    var id: String { habit.id }
    var figure: String {
        today == today.rounded() ? "\(Int(today))" : today.formatted(.number.precision(.fractionLength(1)))
    }
    var entity: HabitEntity { HabitEntity(habit) }
}

/// A tap logs one of the habit; while `undo` is set the same place takes it back.
private struct TallyButton<Label: View>: View {
    let tally: LogTally
    let undo: LastLog?
    @ViewBuilder let label: () -> Label

    var body: some View {
        if let undo {
            Button(intent: UndoLogIntent(undo), label: label)
                .buttonStyle(.plain)
                .accessibilityLabel("Undo \(tally.habit.name)")
        } else {
            Button(intent: LogHabitIntent(habit: tally.entity, via: .widget), label: label)
                .buttonStyle(.plain)
                .accessibilityLabel("Log one \(tally.habit.unitOne) of \(tally.habit.name). \(tally.figure) today.")
        }
    }
}

private struct TallyName: View {
    let tally: LogTally
    let style: TypeStyle

    var body: some View {
        HStack(spacing: Space.xs) {
            WidgetHabitShape(habit: tally.habit, diameter: 10)
            Text(tally.habit.name).type(style).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// A disc ringed in the habit's colour, today's amount at its centre and a + on its edge.
private struct HeroButton: View {
    let tally: LogTally
    let undo: LastLog?
    @Environment(\.look) private var look

    var body: some View {
        TallyButton(tally: tally, undo: undo) {
            ZStack(alignment: .bottomTrailing) {
                GeometryReader { g in
                    let side = min(g.size.width, g.size.height)
                    ZStack {
                        Circle().fill(look.palette.surface2.color)
                        Circle().strokeBorder(look.habitFill(slot: Int(tally.habit.slot)), lineWidth: max(4, side * 0.06))
                            .widgetAccentable()
                        if undo != nil {
                            Text("Undo").type(TypeScale.displayM, .accent).minimumScaleFactor(0.5).padding(side * 0.15)
                        } else {
                            VStack(spacing: 0) {
                                Text(tally.figure).type(TypeScale.monoXL).minimumScaleFactor(0.4).lineLimit(1)
                                    .contentTransition(.numericText())
                                    .widgetAccentable()
                                Text("today").type(TypeScale.bodyS, .muted).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .padding(side * 0.18)
                        }
                    }
                    .frame(width: side, height: side)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .aspectRatio(1, contentMode: .fit)
                if undo == nil { PlusBadge(side: 28) }
            }
            .aspectRatio(1, contentMode: .fit)
        }
    }
}

/// One habit as a row: its shape, name, today's amount and a +.
private struct TallyRow: View {
    let tally: LogTally
    let undo: LastLog?
    @Environment(\.look) private var look

    var body: some View {
        TallyButton(tally: tally, undo: undo) {
            HStack(spacing: Space.xs) {
                WidgetHabitShape(habit: tally.habit, diameter: 10)
                Text(tally.habit.name).type(TypeScale.label).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: Space.xxs)
                if undo != nil {
                    Text("Undo").type(TypeScale.label, .accent).padding(.trailing, Space.xs)
                } else {
                    Text(tally.figure).type(TypeScale.monoM).foregroundStyle(look.habitInk(slot: Int(tally.habit.slot)))
                        .lineLimit(1)
                        .widgetAccentable()
                    PlusBadge(side: 26)
                }
            }
            .padding(.leading, Space.s)
            .padding(.trailing, 5)
            .frame(height: 36)
            .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        }
    }
}

private struct PlusBadge: View {
    let side: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: side * 0.5, weight: .bold))
            .foregroundStyle(look.palette.onAccent.color)
            .frame(width: side, height: side)
            .background(look.palette.accent.color, in: RoundedRectangle(cornerRadius: look.corner(side / 2)))
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

/// The habit's mark: filled, ring or dotted ring in its hue. The shape still tells habits apart where the system
/// draws the widget without colour.
struct WidgetHabitShape: View {
    let habit: WidgetSnapshot.Habit
    let diameter: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        let fill = look.habitFill(slot: Int(habit.slot))
        let width = diameter * 0.22
        Group {
            switch habit.style {
            case .filled: Circle().fill(fill)
            case .ring: Circle().strokeBorder(fill, lineWidth: width)
            case .dotted: Circle().strokeBorder(fill, style: StrokeStyle(lineWidth: width, dash: [width, width]))
            }
        }
        .frame(width: diameter, height: diameter)
        .widgetAccentable()
        .accessibilityHidden(true)
    }
}

struct WidgetMessage: View {
    let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words).type(TypeScale.body, .muted).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension HabitEntity {
    /// The first `count` of the snapshot's top habits.
    static func shown(in snapshot: WidgetSnapshot?, count: Int) -> [HabitEntity] {
        guard let snapshot else { return [] }
        return shownHabits(in: snapshot, chosen: [], count: count).map(HabitEntity.init)
    }

    /// The habits chosen in the widget's settings that still exist, else the 30-day top; at most `count`.
    static func shownHabits(in snapshot: WidgetSnapshot, chosen: [String], count: Int) -> [WidgetSnapshot.Habit] {
        let byID = Dictionary(snapshot.habits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let picked = chosen.compactMap { byID[$0] }
        return Array((picked.isEmpty ? snapshot.top.compactMap { byID[$0] } : picked).prefix(count))
    }
}

/// A widget's background: the theme's surface. The system drops it in tinted and clear Home Screen styles and on
/// the Lock Screen.
struct WidgetGround: View {
    let state: SurfaceState?

    var body: some View { Surface().surfaceLook(state) }

    private struct Surface: View {
        @Environment(\.look) private var look

        var body: some View { look.palette.surface.color }
    }
}
