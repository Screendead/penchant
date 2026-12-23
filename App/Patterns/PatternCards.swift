import Engine
import Kit
import Store
import SwiftUI

/// What the journal shows, drawn: a card a habit, holding only the patterns that stand out.
struct PatternCards: View {
    let habits: [Habit]
    let standing: [Description]

    /// Those that stand out, in the habits' order. Two habits that go together are said once, under the first.
    static func standing(_ report: InsightsReport?, habits: [Habit]) -> [Description] {
        guard let report else { return [] }
        var said = Set<Set<String>>()
        return habits.flatMap { report.descriptions(for: $0.id) }.filter { d in
            guard d.stands else { return false }
            if case .withHabit(let other) = d.kind { return said.insert([d.habitID, other]).inserted }
            return true
        }
    }

    var body: some View {
        VStack(spacing: Space.xs) {
            ForEach(habits, id: \.id) { habit in
                let mine = standing.filter { $0.habitID == habit.id }
                if !mine.isEmpty { PatternCard(habit: habit, patterns: mine) }
            }
        }
    }
}

/// One habit's patterns: its strips side by side, then each comparison as two bars.
struct PatternCard: View {
    let habit: Habit
    let patterns: [Description]
    /// False on the habit's own page.
    var titled = true
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let strips = patterns.filter { if case .strip? = $0.drawn { true } else { false } }
        let rest = patterns.filter { !strips.contains($0) }
        VStack(alignment: .leading, spacing: Space.l) {
            if titled {
                HStack(spacing: Space.xs) {
                    HabitDot(slot: journal.slot(of: habit.id), diameter: 12)
                    Text(habit.name).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
                }
            }
            if !strips.isEmpty {
                AdaptiveRow(spacing: Space.xl) {
                    ForEach(strips, id: \.self) { one($0) }
                }
            }
            ForEach(rest, id: \.self) { one($0) }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
    }

    private func one(_ pattern: Description) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            PatternDrawing(description: pattern)
            if case .strip? = pattern.drawn {
                Text(PatternWords.slice(pattern)).type(TypeScale.label).fixedSize(horizontal: false, vertical: true)
                Text("\(pattern.sliceEntries) of \(pattern.entries) in \(Description.lookbackDays) days")
                    .type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pattern.text)
    }
}

/// A pattern's picture: the week or the day as bars with those it names lit, or the two sides of a comparison as bars.
struct PatternDrawing: View {
    let description: Description
    var height: CGFloat = 56
    /// On a tile: the bars alone, without their words.
    var small = false
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let ink = look.habitInk(slot: journal.slot(of: description.habitID))
        switch description.drawn {
        case .strip(let counts)? where counts.count == 7:
            MiniBars(values: counts.map(Double.init), ink: ink, lit: description.named, height: height, letters: MiniBars.weekdays)
        case .strip(let counts)?:
            HourStrip(values: counts.map(Double.init), ink: ink, height: height)
        case .share(let n, let of, let m, let rest)?:
            let words = PatternWords.share(description, journal: journal)
            sides(
                (Double(n) / Double(max(of, 1)), words.with, "\(n) of \(of) days"),
                (Double(m) / Double(max(rest, 1)), words.without, "\(m) of \(rest) days"), ink: ink)
        case .part(let n, let of)?:
            side((Double(n) / Double(max(of, 1)), PatternWords.tag(description), "\(n) of \(of) entries"), ink: ink)
        case .averages(let a, let b)?:
            let top = max(a, b, .ulpOfOne)
            let words = PatternWords.averages(description)
            sides(
                (a / top, words.with, "\(journal.number((a * 10).rounded() / 10)) a day"),
                (b / top, words.without, "\(journal.number((b * 10).rounded() / 10)) a day"), ink: ink)
        case nil: EmptyView()
        }
    }

    private typealias Side = (share: Double, name: String, figure: String)

    private func sides(_ a: Side, _ b: Side, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            side(a, ink: ink)
            side(b, ink: ink.opacity(0.4))
        }
    }

    private func side(_ side: Side, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            if !small {
                AdaptiveRow(spacing: Space.xs) {
                    Text(side.name).type(TypeScale.label).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Text(side.figure).type(TypeScale.bodyS, .muted)
                }
            }
            ShareBar(share: side.share, ink: ink)
        }
    }
}

enum PatternWords {
    /// "Fridays and Saturdays"; "20:00 to 23:00".
    static func slice(_ d: Description) -> String {
        switch d.kind {
        case .weekdays(let days): Description.weekdayWords(days)
        case .hours(let from): Description.hourWords(from, "to")
        default: ""
        }
    }

    /// On a tile: "Wine on Fridays"; "Wine, Fri and Sat".
    @MainActor static func short(_ d: Description, journal: JournalModel) -> String {
        let habit = journal.habit(d.habitID)?.name ?? ""
        switch d.kind {
        case .weekdays(let days):
            return days.count == 1
                ? "\(habit) on \(slice(d))"
                : "\(habit), " + ListFormatter.localizedString(byJoining: days.map { MealWeekWords.weekdays[$0] })
        case .hours: return "\(habit), \(slice(d))"
        case .triggerShare: return "\(habit), \(tag(d).lowercased())"
        case .withHabit(let id): return "\(habit) with \((journal.habit(id)?.name ?? "").lowercased())"
        case .mealKind(let food): return "\(habit) with \(food)"
        case .sessionDays, .busyEvenings, .moodWord: return "\(habit) \(averages(d).with.lowercased())"
        }
    }

    static func tag(_ d: Description) -> String {
        if case .triggerShare(let path) = d.kind { TriggerTree.labels(path)?.last ?? path } else { "" }
    }

    /// The two sides of a share: "Coffee, days with wine", "Days without".
    @MainActor static func share(_ d: Description, journal: JournalModel) -> (with: String, without: String) {
        let habit = (journal.habit(d.habitID)?.name ?? "").lowercased()
        let other: String =
            switch d.kind {
            case .withHabit(let id): journal.habit(id)?.name ?? ""
            case .mealKind(let food): food.capitalizedFirst
            default: ""
            }
        return ("\(other) on days with \(habit)", "\(other) on days without")
    }

    static func averages(_ d: Description) -> (with: String, without: String) {
        switch d.kind {
        case .sessionDays: ("On training days", "On other days")
        case .busyEvenings: ("On busy evenings", "On other days")
        case .moodWord(let word): ("On days you felt \(word)", "On other days")
        default: ("", "")
        }
    }
}
