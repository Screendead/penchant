import Actions
import Engine
import Kit
import Store
import SwiftUI

/// A habit's page: the day's count and entries, +1, Edit, Your line, Archive.
struct HabitScreen: View {
    let habitID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(habitID: String) { self.habitID = habitID }

    var body: some View {
        Page("Habit", back: { navigator.back() }) {
            if let habit = journal.habit(habitID) {
                content(habit)
            } else {
                Text("That habit isn't there any more.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            }
        }
    }

    @ViewBuilder private func content(_ habit: Habit) -> some View {
        let day = journal.day
        let count = journal.count(of: habit.id, on: day)
        let entries = journal.entries(on: day, habitID: habit.id)

        HStack(spacing: Space.s) {
            HabitDot(slot: journal.slot(of: habit.id))
            Text(habit.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        }
        .padding(.top, Space.l)

        AdaptiveRow(spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(journal.number(count))
                    .type(TrainType.numeralL)
                    .contentTransition(.numericText())
                Text(countWords(count, of: habit, on: day)).type(TypeScale.bodyL, .muted)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !habit.archived && !habit.locked {
                RoundButton("+1", says: "Log one \(habit.name)", diameter: 64) {
                    Task { await journal.logOne(habit) }
                }
            }
        }
        .changes(on: count, Curves.enter, milliseconds: Durations.tallyRoll)
        .padding(.top, Space.xxxl)

        if day == journal.today, let week = weekWords(habit) {
            Chip(week).padding(.top, Space.xl)
        }

        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(entries.reversed(), id: \.id) { entry in
                    LinkRow(
                        journal.amountWords(journal.amount(of: entry), of: habit),
                        lead: journal.timeWords(entry.createdAt.date)
                    ) { navigator.start(.entryEdit(id: entry.id)) }
                }
            }
            .padding(.top, Space.xxl)
            .changes(on: entries.map(\.id))
        }

        if !habit.locked {
            VStack(alignment: .leading, spacing: 0) {
                LinkRow("Your line", value: lineWords(habit)) { navigator.start(.habitLine(id: habit.id)) }
                LinkRow("Edit this habit") { navigator.start(.habitEdit(id: habit.id)) }
                if habit.archived {
                    LinkRow("Bring it back", chevron: false) { Task { await bringBack(habit) } }
                } else {
                    LinkRow("Archive", ink: .muted, chevron: false) { Task { await archive(habit) } }
                }
            }
            .padding(.top, Space.xxl)
        }
    }

    /// "glasses today", "glass on Wed 9 Dec".
    private func countWords(_ count: Double, of habit: Habit, on day: DayKey) -> String {
        let unit = journal.unitWord(count, of: habit)
        return day == journal.today ? "\(unit) today" : "\(unit) on \(journal.dayWords(day))"
    }

    /// "6 glasses this week", Monday to today; nil while it repeats today's count. Today only: the journal's
    /// window reaches back from today, so an older week could be cut short.
    private func weekWords(_ habit: Habit) -> String? {
        let today = journal.today
        var total: Double = 0
        var day = today.monday
        while day <= today {
            total += journal.count(of: habit.id, on: day)
            day = day.adding(days: 1)
        }
        guard total > journal.count(of: habit.id, on: today) else { return nil }
        return "\(journal.amountWords(total, of: habit)) this week"
    }

    private func lineWords(_ habit: Habit) -> String {
        guard let line = habit.line else { return "None" }
        return "\(journal.amountWords(line.amount, of: habit)) a \(line.period.rawValue)"
    }

    private func archive(_ habit: Habit) async {
        let receipt = await journal.run(HabitArchive.self, HabitRef(habitId: habit.id), confirmed: true)
        if receipt?.outcome == .applied { navigator.back() }
    }

    private func bringBack(_ habit: Habit) async {
        await journal.run(HabitUnarchive.self, HabitRef(habitId: habit.id), confirmed: true)
    }
}

extension JournalModel {
    /// "glasses", "glass": the habit's unit word for `count`, as `amountWords` says it.
    func unitWord(_ count: Double, of habit: Habit) -> String {
        String(amountWords(count, of: habit).dropFirst(number(count).count + 1))
    }
}

/// One row leading on: a bold title, an optional value, a chevron, a hairline under it.
private struct LinkRow: View {
    let title: String
    let lead: String?
    let value: String?
    let ink: Ink
    let chevron: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    init(
        _ title: String, lead: String? = nil, value: String? = nil, ink: Ink = .text, chevron: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.lead = lead
        self.value = value
        self.ink = ink
        self.chevron = chevron
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                AdaptiveRow(spacing: Space.s) {
                    if let lead { Text(lead).type(TypeScale.monoM, .muted) }
                    Text(title).type(TypeScale.displayM, ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let value { Text(value).type(TypeScale.body, .muted).multilineTextAlignment(.leading) }
                }
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(look.palette.muted.color)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
    }
}

/// A figure in a rounded outline.
private struct Chip: View {
    let words: String
    @Environment(\.look) private var look

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words)
            .type(TypeScale.label)
            .padding(.horizontal, Space.m)
            .frame(minHeight: Sizes.chipHeight)
            .background(look.palette.surface.color, in: Capsule())
            .overlay(Capsule().strokeBorder(look.palette.line.color, lineWidth: 1))
    }
}
