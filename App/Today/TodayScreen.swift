import Kit
import Store
import SwiftUI

/// Today: the date and Settings, the day line, the put-off walk-through's card, the strip, the Day Dial across the
/// page, the habit rows, then today's session and protein when those areas are on.
struct TodayScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.appLockShown) private var appLockShown
    @Environment(\.todayScrolledToEnd) private var scrolledToEnd
    @Environment(\.look) private var look

    static let margin: CGFloat = Space.gutter
    /// Past this width (a wide window) the dial stops growing.
    static let dialLimit: CGFloat = 440

    var body: some View {
        let today = journal.day == journal.today
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DayHeader()
                VStack(alignment: .leading, spacing: Space.xl) {
                    if (appLockShown ?? app.appLock).turnedItselfOff { AppLockTurnedOffLine() }
                    if today, !journal.walkThrough.isEmpty { NeedsCard().skinCard(.needCard) }
                    if today { TodayStrip() }
                    dial
                    if journal.activeHabits.isEmpty { noHabits } else { rows }
                    TodayTiles()
                }
                .padding(.top, Space.xl)
                .padding(.horizontal, Self.margin)
                .changes(on: journal.day)
            }
            .padding(.bottom, Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(scrolledToEnd ? .bottom : .top)
        .simultaneousGesture(swipe)
        .ground()
    }

    /// Gutter to gutter: the numerals outside the rim reach the frame's edge.
    private var dial: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: Self.dialLimit)
            .overlay {
                GeometryReader { space in
                    DayDial(
                        beads: journal.beads(on: journal.day), centre: centre, diameter: space.size.width, now: now,
                        marks: journal.rimMarks(on: journal.day), hours: true)
                }
            }
            .frame(maxWidth: .infinity)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(journal.activeHabits.enumerated()), id: \.element.id) { index, habit in
                if index > 0 { look.palette.line.color.frame(height: 1) }
                HabitRow(habit: habit)
            }
        }
    }

    private var noHabits: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("No habits.").type(TypeScale.bodyL, .muted)
            PrimaryButton("Add a habit") { navigator.start(.habitNew) }
        }
    }

    /// The hub's line: how many entries the day holds.
    private var centre: String {
        let n = journal.entries(on: journal.day).count
        return n == 1 ? "1 entry" : "\(n) entries"
    }

    /// The hand, on today only: a past day has no now.
    private var now: Int? {
        journal.day == journal.today ? journal.days.clockMinutes(of: journal.clock()) : nil
    }

    /// A sideways swipe: to the right for the day before, to the left for the day after, never past today.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { drag in
            let dx = drag.translation.width
            guard abs(dx) > 60, abs(dx) > abs(drag.translation.height) * 1.5 else { return }
            showDay(journal, by: dx > 0 ? -1 : 1, look: look)
        }
    }
}

/// Moves the day Today shows by `offset` days, refusing any day after today.
@MainActor func showDay(_ journal: JournalModel, by offset: Int, look: Look) {
    let next = journal.day.adding(days: offset)
    guard next <= journal.today, next != journal.day else { return }
    withAnimation(look.change()) { journal.day = next }
}

extension EnvironmentValues {
    /// For renders: Today opened at the end of its page, where the rows and tiles are.
    @Entry var todayScrolledToEnd = false
}
