import Foundation
import Store

/// The status line (`today-and-needs.md` section 1): the day so far, then what is next today. Phone-only, no
/// Claude. It never praises, never states a finding and never compares without both numbers (Jack's copy rules,
/// `themes-and-design.md` 4a).
///
/// It counts calendar days, as Today's habit rows and the dial do (`history-and-settings.md` 2.2) and as
/// `usualByNow` counts: a 01:00 drink is on today's line, not last night's.
public enum StatusLine {
    public static func make(
        habits: [NeedsHabit], days: JournalDays, sessionDoneToday: Bool, next: ScheduledMoment?, now: Date
    ) -> String {
        let first = sessionDoneToday ? "Session done." : daySoFar(habits: habits, days: days, now: now)
        return [first, next?.words].compactMap { $0 }.joined(separator: " ")
    }

    static func daySoFar(habits: [NeedsHabit], days: JournalDays, now: Date) -> String {
        let model = days.dayModel
        let today = model.day(containing: now)
        // The last use today at or before now of each live habit with a count today.
        var lastAt: [String: Date] = [:]
        for use in days.uses where use.measure > 0 && use.at <= now && model.day(containing: use.at) == today {
            lastAt[use.habitID] = max(lastAt[use.habitID] ?? use.at, use.at)
        }
        let logged = habits.filter { !$0.info.archived && lastAt[$0.id] != nil }
        guard !logged.isEmpty else { return "Nothing logged yet." }

        struct Row { let habit: NeedsHabit; let count: Double; let usual: Double?; let gap: Double; let at: Date }
        let rows = logged.map { h -> Row in
            let count = days.total(h.id, on: today)
            let usual = days.usualByNow(h.id, at: now)
            // Shown numbers decide whether the two differ, so "3. Usually 3 by now." never appears.
            let shownUsual = usual.flatMap { number($0) == number(count) ? nil : $0 }
            return Row(habit: h, count: count, usual: shownUsual,
                       gap: shownUsual.map { abs($0 - count) } ?? 0, at: lastAt[h.id]!)
        }
        // The habit furthest from its usual by now; on a tie or when none differs, the one logged last.
        let pick = rows.max { a, b in a.gap != b.gap ? a.gap < b.gap : a.at < b.at }!
        let counted = amount(pick.count, of: pick.habit) + "."
        return pick.usual.map { counted + " Usually \(number($0)) by now." } ?? counted
    }

    /// The receipt's words (`Logged 2 glasses of Wine`): "2 glasses of Wine", or "3 vapes" when the unit words
    /// already name the habit. A habit counted in plain items reads "Coffee: 3", since "3 items" names nothing.
    static func amount(_ count: Double, of habit: NeedsHabit) -> String {
        let shown = number(count)
        let one = shown == "1"
        let unit: String
        if let label = habit.unitLabel {
            unit = one ? habit.unitSingular ?? label : label
        } else if habit.unit != .item {
            unit = one ? habit.unit.rawValue : habit.unit.rawValue + "s"
        } else {
            return "\(habit.name): \(shown)"
        }
        let name = habit.name.lowercased()
        let named = !name.isEmpty && (unit.lowercased().contains(name) || name.contains(unit.lowercased()))
        return named ? "\(shown) \(unit)" : "\(shown) \(unit) of \(habit.name)"
    }

    /// At most one decimal, no grouping, the same in every region: "4", "3.5".
    static func number(_ x: Double) -> String {
        let tenths = (x * 10).rounded()
        if tenths.truncatingRemainder(dividingBy: 10) == 0 { return String(Int(tenths / 10)) }
        return String(format: "%.1f", tenths / 10)
    }
}
