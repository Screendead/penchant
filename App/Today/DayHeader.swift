import Kit
import Store
import SwiftUI

/// The day with an arrow either side, and Settings. A tap on the day opens the months to pick from; a sideways
/// swipe on Today moves a day too.
struct DayHeader: View {
    @Binding var picking: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let isToday = journal.day == journal.today
        PlaceHeader {
            HStack(spacing: 0) {
                DayArrow(forward: false) { showDay(journal, by: -1, look: look) }
                Button {
                    withAnimation(look.change()) { picking.toggle() }
                } label: {
                    PlaceTitle(isToday ? "Today" : journal.dayWords(journal.day), detail: isToday ? journal.dayWords(journal.day) : nil)
                        .frame(minHeight: Sizes.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today.date")
                .accessibilityHint(picking ? "Back to the day" : "Pick a day")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: showDay(journal, by: 1, look: look)
                    case .decrement: showDay(journal, by: -1, look: look)
                    @unknown default: break
                    }
                }
                if !isToday { DayArrow(forward: true) { showDay(journal, by: 1, look: look) }.transition(.opacity) }
            }
        }
    }
}

/// A day back or on.
struct DayArrow: View {
    let forward: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        Button(action: action) {
            AppIcon(.back, size: Sizes.tabIcon - Space.xxs)
                .scaleEffect(x: forward ? -1 : 1)
                .foregroundStyle(look.palette.text.color)
                .frame(width: Space.xxl, height: Sizes.hitTarget, alignment: forward ? .trailing : .leading)
                // The target runs past the glyph's slot, out into the gutter or the gap after the day.
                .contentShape(Rectangle().inset(by: -Space.xs + 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(forward ? "The day after" : "The day before")
        .accessibilityIdentifier(forward ? "day.next" : "day.previous")
    }
}

/// The months to pick a day from, this one at the foot with last month over it, so either is one tap away. Days
/// after today cannot be picked.
struct DayPicker: View {
    let day: DayKey
    let pick: (DayKey) -> Void
    @State private var logged: [DayKey: Set<String>] = [:]
    @Environment(JournalModel.self) private var journal

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.xl) {
                ForEach(months, id: \.self) { month in MonthGrid(first: month, day: day, days: logged, pick: pick) }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.m)
        }
        .defaultScrollAnchor(.bottom)
        .task(id: journal.wholeRevision) {
            var out: [DayKey: Set<String>] = [:]
            for entry in await journal.allEntries() { out[journal.days.day(containing: entry.createdAt.date), default: []].insert(entry.viceID) }
            logged = out
        }
    }

    /// The first day of each month from the oldest habit's, or a year ago if that is earlier, to this one.
    private var months: [DayKey] {
        let last = journal.today
        let start = journal.habits.map { journal.days.day(containing: $0.createdAt.date) }.min() ?? last
        let span = max(12, (last.year - start.year) * 12 + last.month - start.month)
        return (0...span).reversed().compactMap { back in
            let index = last.year * 12 + last.month - 1 - back
            return DayKey(year: index / 12, month: index % 12 + 1, day: 1)
        }
    }
}

/// One month, Monday first.
private struct MonthGrid: View {
    let first: DayKey
    let day: DayKey
    /// The habits logged on each day.
    let days: [DayKey: Set<String>]
    let pick: (DayKey) -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title).type(TypeScale.displayM).accessibilityAddTraits(.isHeader)
            VStack(spacing: Space.xxs) {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(["M", "T", "W", "T", "F", "S", "S"][i]).type(TypeScale.monoS, .muted).frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                ForEach(weeks, id: \.first) { week in
                    HStack(spacing: 0) {
                        ForEach(week, id: \.self) { d in
                            if d.month == first.month { cell(d) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                        }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func cell(_ d: DayKey) -> some View {
        let on = d == day, today = d == journal.today, late = d > journal.today
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        return Button { pick(d) } label: {
            Text("\(d.day)")
                .type(TypeScale.monoM, on ? .onAccent : .text)
                .frame(width: Sizes.hitTarget, height: Sizes.hitTarget)
                .background(on ? look.palette.accent.color : .clear, in: shape)
                .overlay { if today && !on { shape.strokeBorder(look.palette.outline.color, lineWidth: 1.5) } }
                .overlay(alignment: .bottom) { dots(d, on: on).padding(.bottom, 4) }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(late)
        .opacity(late ? 0.3 : 1)
        .accessibilityLabel(([journal.longDayWords(d)] + logged(d).map { journal.habits[$0].name }).joined(separator: ", "))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The habits logged that day, by their places.
    private func logged(_ d: DayKey) -> [Int] {
        (days[d] ?? []).map(journal.slot(of:)).sorted()
    }

    private func dots(_ d: DayKey, on: Bool) -> some View {
        HStack(spacing: 1.5) {
            ForEach(logged(d).prefix(6), id: \.self) { slot in
                if on { Circle().fill(look.palette.onAccent.color).frame(width: 4, height: 4) } else { HabitDot(slot: slot, diameter: 4) }
            }
        }
    }

    private var weeks: [[DayKey]] {
        var out: [[DayKey]] = []
        var monday = first.monday
        while monday <= first || monday.month == first.month {
            // This month stops at this week.
            if monday > journal.today { break }
            out.append((0..<7).map { monday.adding(days: $0) })
            monday = monday.adding(days: 7)
        }
        return out
    }

    /// "November", with its year once it is not this one.
    private var title: String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).month(.wide)
        if first.year != journal.today.year { style = style.year() }
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: first).addingTimeInterval(12 * 3600).formatted(style)
    }
}
