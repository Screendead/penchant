import Actions
import Kit
import Store
import SwiftUI

/// "What are you logging?" A tap on a habit logs one at once and closes; its amount, or holding the row, opens the
/// amount and time.
struct LogChooser: View {
    let day: DayKey
    @State private var more: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @State private var logging = false

    /// `more` opens on the second page, for renders.
    init(day: DayKey, more: Bool = false) {
        self.day = day
        _more = State(initialValue: more)
    }

    /// A locked habit takes no entries, so it is not offered.
    private var habits: [Habit] { journal.activeHabits.filter { !$0.locked } }
    private var eats: Bool { journal.chosen.contains(.food) }
    private var feels: Bool { journal.tracksMood }
    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(more) { more in
            if more { morePage } else { firstPage }
        }
    }

    private var firstPage: some View {
        FlowPage(
            "What are you logging?", eyebrow: day == journal.today ? nil : journal.longDayWords(day), leave: close,
            secondary: FlowAction("Something else") { more = true }
        ) {
            VStack(spacing: Space.xl) {
                IconButton(.camera, "Read a label") { navigator.start(.label(.log(day: day))) }
                if habits.isEmpty {
                    ChoiceRow("Add a habit", quiet: true) { navigator.start(.habitNew) }
                } else {
                    VStack(spacing: Space.xs) { ForEach(habits, id: \.id, content: row) }.disabled(logging)
                }
                AdaptiveRow(spacing: Space.xs) {
                    if eats {
                        LogTile("A meal", { AppIcon(.food) }) { navigator.start(.meal(day: day)) }
                    }
                    if feels {
                        LogTile("Mood", { MoodMark() }) { navigator.start(.mood(entryID: nil)) }
                    }
                }
            }
        }
    }

    private var morePage: some View {
        FlowPage("Something else", back: { more = false }, leave: close) {
            // Each row's flow belongs to its own owner; the chooser only routes.
            VStack(spacing: ChoiceRow.gap) {
                if !eats { ChoiceRow("A meal") { navigator.start(.meal(day: day)) } }
                if !feels { ChoiceRow("A mood") { navigator.start(.mood(entryID: nil)) } }
                // A household's shelves keep no shops yet; the spine routes them to the person's own.
                if !journal.shelfHome.shared { ChoiceRow("A shop") { navigator.start(.shop(id: nil)) } }
                if !habits.isEmpty { ChoiceRow("Earlier days") { navigator.start(.earlierDays) } }
                ChoiceRow("An urge") { navigator.start(.urge(habitID: nil)) }
                ChoiceRow("A note") { navigator.start(.dayNote(day: day)) }
                ChoiceRow("A workout") { navigator.start(.workout) }
                ChoiceRow("Weight") { navigator.start(.weight) }
            }
        }
    }

    private func row(_ habit: Habit) -> some View {
        LogRow(habit: habit) {
            logging = true
            Task {
                guard let receipt = await journal.logOne(habit, on: day) else { return logging = false }
                switch receipt.outcome {
                case .applied: navigator.askMood(after: receipt, of: habit.id, in: journal, settings: settings)
                case .needsConfirm: navigator.start(.logHabit(id: habit.id, day: day))
                default: logging = false
                }
            }
        } amount: {
            navigator.start(.logHabit(id: habit.id, day: day))
        }
    }
}

/// A habit to log: a tap on it logs one; its amount at the trailing edge opens the amount and time.
private struct LogRow: View {
    let habit: Habit
    let log: () -> Void
    let amount: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.look) private var look

    var body: some View {
        // Under the name at the largest text sizes, where beside it there is no room for a word.
        AdaptiveRow(spacing: 0) {
            TapOrHold(tap: log, hold: amount) { act in
                Button(action: act) {
                    HStack(spacing: Space.s) {
                        HabitDot(slot: journal.slot(of: habit.id))
                        Text(habit.name).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    }
                    .padding(.leading, Space.l)
                    .padding(.vertical, Space.xs)
                    .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.linkRow))
                .accessibilityHint("Logs \(journal.amountWords(1, of: habit))")
            }
            Button(action: amount) {
                HStack(spacing: Space.xs) {
                    Text(journal.amountWords(1, of: habit)).type(TypeScale.body, .muted).multilineTextAlignment(.trailing)
                    AppIcon(.back, size: Space.m).scaleEffect(x: -1).foregroundStyle(look.palette.muted.color)
                }
                .padding(.leading, size.isAccessibilitySize ? Space.l : Space.m)
                .padding(.trailing, Space.m)
                .frame(minHeight: size.isAccessibilitySize ? Sizes.hitTarget : ChoiceRow.height)
                .padding(.bottom, size.isAccessibilitySize ? Space.s : 0)
                .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityLabel("\(habit.name), amount and time")
        }
        .card(.tile)
    }
}

/// A filled button with its glyph before the words.
struct IconButton: View {
    let glyph: AppGlyph
    let title: String
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ glyph: AppGlyph, _ title: String, action: @escaping () -> Void) {
        self.glyph = glyph
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                // Neon's lit tube would be lost on the filled button.
                if look.theme.id == Theme.neon.id { PaperIcon(glyph: glyph, on: false, size: Sizes.tabIcon) } else { AppIcon(glyph) }
                Text(title).type(TypeScale.rowTitle, .onAccent)
            }
            .foregroundStyle(look.palette.onAccent.color)
            .padding(.horizontal, Space.l)
            .frame(maxWidth: .infinity, minHeight: ChoiceRow.height)
            .background(look.palette.accent.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
        }
        .buttonStyle(SkinPress(.primaryButton))
    }
}

/// A meal or a mood: its mark and its word, half the page wide.
private struct LogTile<Mark: View>: View {
    let title: String
    let mark: Mark
    let action: () -> Void

    init(_ title: String, @ViewBuilder _ mark: () -> Mark, action: @escaping () -> Void) {
        self.title = title
        self.mark = mark()
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                mark
                Text(title).type(TypeScale.rowTitle)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
            .card(.tile)
        }
        .buttonStyle(SkinPress(.card))
    }
}

/// The mood wheel, small: the seven families' colours on a ring.
private struct MoodMark: View {
    @Environment(\.look) private var look

    var body: some View {
        let families = MoodVocabulary.shared.families
        let mood = look.palette.mood
        ZStack {
            ForEach(Array(families.enumerated()), id: \.element.id) { i, family in
                let n = CGFloat(families.count)
                Circle()
                    .trim(from: CGFloat(i) / n + 0.015, to: CGFloat(i + 1) / n - 0.015)
                    .stroke(mood.family(family.id).fill.color, lineWidth: 6)
            }
        }
        .rotationEffect(.degrees(-90 - 180 / Double(max(families.count, 1))))
        .padding(4)
        .frame(width: Sizes.tabIcon, height: Sizes.tabIcon)
        .accessibilityHidden(true)
    }
}

extension JournalModel {
    /// One of `habit` on `day`, in one tap.
    @discardableResult
    func logOne(_ habit: Habit, on day: DayKey) async -> ActionReceipt? {
        let id = ActionContext.firestoreID()
        if day == today {
            showToday()
            arrives(id, from: nil)
        }
        let receipt = await run(EntryLog.self, .init(habitId: habit.id, quantity: 1, at: defaultTime(on: day)), via: .oneTap, id: id)
        if receipt?.outcome == .applied { flashRow(habit.id) }
        return receipt
    }

    /// `minutes` past midnight by the clock on `day`, the hour the clocks change included.
    func time(_ minutes: Int, on day: DayKey) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = days.start(of: day)
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: start)
            ?? start.addingTimeInterval(Double(minutes) * 60)
    }

    /// "today", "yesterday", "Tue 8 Dec".
    func nearDayWords(_ day: DayKey) -> String {
        if day == today { return "today" }
        if day == today.adding(days: -1) { return "yesterday" }
        return dayWords(day)
    }
}
