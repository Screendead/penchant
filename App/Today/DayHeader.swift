import Engine
import Kit
import Store
import SwiftUI

/// The date with its arrows, the round Settings button, and the day line under them.
struct DayHeader: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let isToday = journal.day == journal.today
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                arrow("chevron.left", says: "Day before") { showDay(journal, by: -1, look: look) }
                Button {
                    showDay(journal, by: journal.day.days(to: journal.today), look: look)
                } label: {
                    Text(journal.dayWords(journal.day))
                        .type(TrainType.eyebrow, .muted)
                        .textCase(.uppercase)
                        .frame(minHeight: Sizes.hitTarget)
                }
                .buttonStyle(.plain)
                // Not disabled on today: a disabled button greys the date.
                .allowsHitTesting(!isToday)
                .accessibilityHint(isToday ? "" : "Back to today")
                arrow("chevron.right", says: "Day after") { showDay(journal, by: 1, look: look) }
                    .opacity(isToday ? 0 : 1)
                    .disabled(isToday)
                    .accessibilityHidden(isToday)
                Spacer(minLength: Space.s)
                settings
            }
            .padding(.leading, Space.xs)
            .padding(.trailing, Space.gutter)
            .padding(.top, Space.xxs)
            if let line {
                Text(line)
                    .type(TypeScale.displayL)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, TodayScreen.margin)
                    .padding(.top, Space.s)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    /// The status line, for today only: its words ("yet", "by now") speak of the present.
    private var line: String? {
        guard journal.day == journal.today else { return nil }
        let input = NeedsInput(habits: journal.activeHabits, entries: journal.entries)
        let days = JournalDays(dayModel: journal.days, habits: input.habits.map(\.info), uses: input.uses)
        return StatusLine.make(habits: input.habits, days: days, sessionDoneToday: false, next: nil, now: journal.clock())
    }

    private func arrow(_ symbol: String, says: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(look.color(.muted))
                .frame(width: Sizes.hitTarget, height: Sizes.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(says)
    }

    private var settings: some View {
        Button { navigator.open(.settings) } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(look.color(.text))
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(look.palette.outline.color, lineWidth: 1.5))
                .frame(width: Sizes.hitTarget, height: Sizes.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }
}
