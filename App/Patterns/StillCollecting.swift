import Engine
import Kit
import Store
import SwiftUI

/// Under the patterns: each habit with none, and what it is waiting for.
struct StillCollecting: View {
    /// The habits with nothing standing out.
    let habits: [Habit]
    @Environment(JournalModel.self) private var journal
    @State private var days: [String: Int]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let days, !habits.isEmpty {
                PatternsHeading("Still collecting")
                RowCard {
                    ForEach(habits, id: \.id) { habit in
                        HStack(spacing: Space.s) {
                            HabitDot(slot: journal.slot(of: habit.id), diameter: 12)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(habit.name).type(TypeScale.cardRow)
                                Text(Self.reason(days[habit.id] ?? 0)).type(TypeScale.bodyS, .muted)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, Space.s)
                        .frame(maxWidth: .infinity, minHeight: Sizes.cardRow, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, Space.xs)
            }
        }
        .task(id: journal.wholeRevision) {
            let entries = await journal.entries(from: journal.today.adding(days: 1 - Description.lookbackDays))
            var logged: [String: Set<DayKey>] = [:]
            for entry in entries where journal.amount(of: entry) > 0 {
                logged[entry.viceID, default: []].insert(journal.days.day(containing: entry.createdAt.date))
            }
            days = logged.mapValues(\.count)
        }
    }

    static func reason(_ days: Int) -> String {
        days < Description.minimumDays
            ? "Logged on \(days) \(days == 1 ? "day" : "days") of the last \(Description.lookbackDays). It takes \(Description.minimumDays)."
            : "No weekday, hour or tag stands out in the last \(Description.lookbackDays) days."
    }
}
