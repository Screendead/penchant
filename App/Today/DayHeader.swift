import Kit
import Store
import SwiftUI

/// The day and Settings, and the day line under them. The day changes by a sideways swipe on Today; a tap on an
/// earlier day's name returns to today.
struct DayHeader: View {
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let isToday = journal.day == journal.today
        VStack(alignment: .leading, spacing: 0) {
            PlaceHeader {
                Button {
                    showDay(journal, by: journal.day.days(to: journal.today), look: look)
                } label: {
                    PlaceTitle(isToday ? "Today" : journal.dayWords(journal.day), detail: isToday ? journal.dayWords(journal.day) : nil)
                        .frame(minHeight: Sizes.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Not disabled on today: a disabled button greys the date.
                .allowsHitTesting(!isToday)
                .accessibilityIdentifier("today.date")
                .accessibilityHint(isToday ? "" : "Back to today")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: showDay(journal, by: 1, look: look)
                    case .decrement: showDay(journal, by: -1, look: look)
                    @unknown default: break
                    }
                }
            }
            if let line {
                Text(line)
                    .type(TypeScale.displayL)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, Space.s)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    /// The status line, for today only: its words ("yet", "by now") speak of the present.
    private var line: String? {
        journal.day == journal.today ? journal.dayLine : nil
    }
}
