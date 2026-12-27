import Kit
import Store
import SwiftUI

/// Today on one screen: the day, what is needed or the day line, the Day Dial, every habit with its count and +1,
/// then today's session and food, and the week's line.
struct TodayScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.accountFeed) private var account
    @Environment(\.appLockShown) private var appLockShown
    @Environment(\.todayScrolledToEnd) private var scrolledToEnd
    @Environment(\.look) private var look
    @State private var picking = false
    /// The hour of a joined arc, its entries listed to pick from.
    @State private var busyHour: Int?
    @Environment(SettingsModel.self) private var settings

    /// `picking` opens on the months, for renders.
    init(picking: Bool = false) { _picking = State(initialValue: picking) }

    var body: some View {
        VStack(spacing: 0) {
            DayHeader(picking: $picking)
            ZStack {
                if picking {
                    DayPicker(day: journal.day) { day in
                        withAnimation(look.change()) {
                            journal.day = day
                            picking = false
                        }
                    }
                    .overlay(alignment: .top) { LineRule() }
                    .transition(.opacity)
                } else {
                    GeometryReader { window in
                        ScrollView { column(window.size.height) }
                            .scrollBounceBehavior(.basedOnSize)
                            .defaultScrollAnchor(scrolledToEnd ? .bottom : .top)
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .onChange(of: journal.day) { picking = false }
        .popup(isPresented: Binding(get: { busyHour != nil }, set: { if !$0 { busyHour = nil } })) {
            if let hour = busyHour { hourCard(hour) }
        }
    }

    /// The entries of a joined arc, to pick one from.
    private func hourCard(_ hour: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(String(format: "%02d:00 to %02d:00", hour, (hour + 1) % 24)).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
            RowCard {
                ForEach(journal.entries(on: journal.day).filter { journal.days.clockMinutes(of: $0.createdAt.date) / 60 == hour }, id: \.id) { entry in
                    if let habit = journal.habit(entry.viceID) {
                        LinkRow(habit.name, lead: journal.timeWords(entry.createdAt.date), value: journal.amountWords(journal.amount(of: entry), of: habit)) {
                            busyHour = nil
                            // Once the card has gone: a window over the page holds back the next.
                            Task {
                                try? await Task.sleep(for: .milliseconds(250))
                                navigator.start(.entryEdit(id: entry.id))
                            }
                        }
                    }
                }
            }
            SecondButton("Cancel") { busyHour = nil }
        }
    }

    private func column(_ height: CGFloat) -> some View {
        let today = journal.day == journal.today
        let need = today ? journal.answerable(journal.walkThrough, account).first : nil
        return TodayColumn(viewport: height) {
            if (appLockShown ?? app.appLock).turnedItselfOff { AppLockTurnedOffLine() }
            if need != nil {
                NeedsCard()
            } else if today {
                Text(journal.dayLine)
                    .type(TypeScale.displayL)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            if journal.offline { OfflineLines() }
            // Not on the whole page: a weigh-in's line on the card is dragged sideways too.
            dial.contentShape(Rectangle()).simultaneousGesture(swipe).zIndex(1).todayPart(.dial)
            if journal.tracksMood { MoodDayLine(day: journal.day) }
            if let note = journal.dayNote(on: journal.day)?.text, !note.isEmpty { DayNoteLine(day: journal.day, note: note) }
            if settings.isOn(.stillInYouOnToday) { StillInYouLine() }
            if journal.activeHabits.isEmpty { noHabits } else { HabitTiles(habits: journal.activeHabits).simultaneousGesture(swipe) }
            TodayTiles().todayPart(.after)
            if today {
                WaitingRows().todayPart(.after)
                TodayStrip().todayPart(.after)
            }
        }
        .padding(.horizontal, Space.gutter)
        .changes(on: journal.day)
        .changes(on: need?.id)
    }

    /// The numerals outside the rim reach the frame's edge.
    private var dial: some View {
        GeometryReader { space in
            DayDial(
                beads: journal.beads(on: journal.day), centre: centre, diameter: space.size.width, now: now,
                marks: journal.rimMarks(on: journal.day) + journal.sessionsToCome(on: journal.day) + moodMarks, hours: true,
                arrival: arrival, band: settings.isOn(.stillInYouOnToday) ? journal.bodyBand(on: journal.day) : [], tapped: open)
        }
    }

    /// The bead that last set off, waiting while a page covers the dial.
    private var arrival: BeadArrival? {
        journal.arrival.map { BeadArrival(id: $0.id, from: $0.from, waits: navigator.flow != nil) }
    }

    /// A tap on the dial opens what is there, to read or change.
    private func open(_ hit: DialHit) {
        switch hit {
        case .bead(let id): navigator.start(.entryEdit(id: id))
        case .hour(let hour, _): busyHour = hour
        case .mark(let id):
            if id.hasPrefix("mood-") { navigator.start(.moodEdit(id: String(id.dropFirst(5)))) }
            if id.hasPrefix("meal-") { navigator.start(.mealEdit(id: String(id.dropFirst(5)))) }
            if id.hasPrefix("session-") { navigator.open(.sessionLog(id: String(id.dropFirst(8)))) }
            if id.hasPrefix("coming-") { navigator.start(.plannedSession(ref: String(id.dropFirst(7)))) }
        }
    }

    /// Each mood given for its moment, as a petal a feeling. One about the day overall has no time, and one made after
    /// midnight about the day before would sit at the wrong end: the line under the dial has those.
    private var moodMarks: [RimMark] {
        journal.moods(on: journal.day).compactMap { mood in
            guard case .log(let log)? = mood.content, log.span == .now else { return nil }
            let petals =
                log.cantSay || log.feelings.isEmpty
                ? [RimPetal(fill: nil, strength: nil)]
                : log.feelings.map { RimPetal(fill: look.palette.mood.family($0.family).fill, strength: $0.strength.map(Int.init)) }
            return RimMark(
                moodID: "mood-\(mood.id)", minute: journal.days.clockMinutes(of: mood.createdAt.date), petals: petals,
                label: "Felt \(MoodStrength.says(log).joined(separator: " and ").lowercased()) at \(journal.timeWords(mood.createdAt.date))")
        }
    }

    private var noHabits: some View {
        PrimaryButton("Add a habit") { navigator.start(.habitNew) }
    }

    /// The hub's line: how many entries the day holds. Offline, a day this phone has nothing of may not be clear.
    private var centre: String {
        let n = journal.entries(on: journal.day).count
        if n == 0 { return journal.offline ? "Nothing on this device" : journal.day == journal.today ? "A clear day so far" : "A clear day" }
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

/// Today's column. The dial gives way: it takes the height the rest leaves of `viewport`, never under `least` nor
/// wider than the page. What comes `.after` the habits joins the first screen when the dial can spare the room, and
/// otherwise shows its top edge under the habits.
struct TodayColumn: Layout {
    enum Part { case fixed, dial, after }

    struct PartKey: LayoutValueKey { static let defaultValue = Part.fixed }

    let viewport: CGFloat

    static let least: CGFloat = 240
    static let most: CGFloat = 440
    static let gap: CGFloat = Space.xs
    private static let edge: CGFloat = Space.xs
    private static let peek: CGFloat = Space.xl
    /// The most empty space the dial keeps above and below when few habits leave a lot of it.
    private static let slack: CGFloat = Space.xl

    /// The parts' heights at `width`: a page is measured several times for each change, and its cards are most of the cost.
    struct Measured {
        var width: CGFloat?
        var heights: [CGFloat] = []
    }

    func makeCache(subviews: Subviews) -> Measured { Measured() }

    private func plan(_ width: CGFloat, _ subviews: Subviews, _ cache: inout Measured)
        -> (heights: [CGFloat], side: CGFloat, slack: CGFloat)
    {
        if cache.width != width {
            cache = Measured(
                width: width,
                heights: subviews.map {
                    $0[PartKey.self] == .dial ? 0 : $0.sizeThatFits(.init(width: width, height: nil)).height
                })
        }
        var heights = cache.heights
        func total(_ parts: Set<Part>) -> CGFloat {
            zip(subviews, heights).filter { parts.contains($0.0[PartKey.self]) }.reduce(0) { $0 + $1.1 + Self.gap }
        }
        let first = 2 * Self.edge + total([.fixed]), after = total([.after])
        let whole = viewport - first - after
        let room = whole >= Self.least ? whole : viewport - first - (after > 0 ? Self.peek : 0)
        let side = min(max(Self.least, room), width, Self.most)
        let slack = min(max(0, room - side) / 2, Self.slack)
        for (i, view) in subviews.enumerated() where view[PartKey.self] == .dial { heights[i] = side }
        return (heights, side, slack)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Measured) -> CGSize {
        let width = proposal.width ?? 0
        let plan = plan(width, subviews, &cache)
        let height = plan.heights.reduce(0, +) + Self.gap * CGFloat(max(subviews.count - 1, 0)) + 2 * plan.slack + 2 * Self.edge
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Measured) {
        let plan = plan(bounds.width, subviews, &cache)
        var y = bounds.minY + Self.edge
        for (view, height) in zip(subviews, plan.heights) {
            if view[PartKey.self] == .dial {
                y += plan.slack
                view.place(
                    at: CGPoint(x: bounds.midX, y: y), anchor: .top, proposal: .init(width: plan.side, height: plan.side))
                y += plan.slack
            } else {
                view.place(at: CGPoint(x: bounds.minX, y: y), proposal: .init(width: bounds.width, height: height))
            }
            y += height + Self.gap
        }
    }
}

extension View {
    func todayPart(_ part: TodayColumn.Part) -> some View { layoutValue(key: TodayColumn.PartKey.self, value: part) }
}

extension EnvironmentValues {
    /// For renders: Today opened at the end of its page, where the tiles and the week's line are.
    @Entry var todayScrolledToEnd = false
}
