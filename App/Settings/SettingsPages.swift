import Actions
import Kit
import Store
import SwiftUI

// Settings' pages beyond the first. Each row reads and writes `SettingsModel` by its `SettingKey`.

struct AppearanceSettingsScreen: View {
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal
    @State private var choosingMotion = false

    var body: some View {
        ZStack { if choosingMotion { motionPage } else { list } }.changes(on: choosingMotion)
    }

    static func motion(_ choice: MotionChoice) -> String {
        switch choice {
        case .system: "Follow system"
        case .reduce: "Reduce"
        case .full: "Full"
        }
    }

    private var motionPage: some View {
        FlowPage("Reduce motion", back: { choosingMotion = false }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(MotionChoice.allCases, id: \.self) { choice in
                    ChoiceRow(Self.motion(choice), selected: settings.motion == choice) {
                        settings.set([.reduceMotion: .name(choice.rawValue)], words: "Motion: \(Self.motion(choice).lowercased()).", offerIn: journal)
                        choosingMotion = false
                    }
                }
            }
        }
    }

    private var list: some View {
        SettingsPage(title: "Appearance") {
            VStack(spacing: Space.m) {
                ForEach(Theme.all) { theme in
                    ThemeWindow(theme: theme, chosen: settings.theme.id == theme.id) {
                        if theme.id != settings.theme.id { Leaving.shared.takeTheme() }
                        settings.set([.theme: .name(theme.id)], words: "\(theme.name) theme.", offerIn: journal)
                    }
                }
            }
            .padding(.top, RowGroup<EmptyView>.gap)
            if settings.theme.brightnesses.count > 1 {
                VStack(spacing: 0) {
                    GroupLabel("Light or dark")
                    Segments("Light or dark", Appearance.allCases.map { .init($0, $0.title) }, selected: settings.appearance) { next in
                        settings.set([.appearance: .name(next.rawValue)], words: "\(next.title).", offerIn: journal)
                    }
                }
                .padding(.top, RowGroup<EmptyView>.gap)
            }
            RowGroup {
                LinkRow("Reduce motion", value: Self.motion(settings.motion)) { choosingMotion = true }
            }
        }
    }
}

/// A theme to choose, as a window into it: today's dial on its ground, moving as it does.
private struct ThemeWindow: View {
    let theme: Theme
    let chosen: Bool
    let choose: () -> Void

    var body: some View { ThemeWindowFace(name: theme.name, chosen: chosen, choose: choose).dressed(theme) }
}

private struct ThemeWindowFace: View {
    let name: String
    let chosen: Bool
    let choose: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    private static let dial: CGFloat = 150

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        Button(action: choose) {
            HStack(spacing: Space.l) {
                DayDial(
                    beads: journal.beads(on: journal.today), diameter: Self.dial, now: journal.days.clockMinutes(of: journal.clock()))
                Text(name).type(TypeScale.displayL).lineLimit(1).minimumScaleFactor(0.6)
                    // Neon's sun stands right behind the name.
                    .shadow(color: look.palette.bg.color, radius: 3)
                    .shadow(color: look.palette.bg.color.opacity(0.8), radius: 8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    look.palette.bg.color
                    Ambient(rate: look.skin.ambientRates.backdrop) { t in look.skin.backdrop(look: look, t: t, under: .cards) }
                }
                .clipShape(shape)
            }
            .overlay { shape.strokeBorder(chosen ? look.palette.accent.color : look.palette.outline.color, lineWidth: chosen ? 3 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(SkinPress(.card))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

struct PrivacySettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal

    var body: some View {
        SettingsPage(title: "Privacy") {
            RowGroup {
                SwitchRow(
                    "Send crash reports",
                    on: Binding(
                        get: { settings.isOn(.crashReports) },
                        set: { on in
                            let crash = app.services.crash
                            let change = settings.set([.crashReports: .on(on)])
                            crash.setEnabled(on)
                            journal.offer(change, words: on ? "Crash reports on." : "Crash reports off.") {
                                settings.restore(change)
                                crash.setEnabled(!on)
                            }
                        }))
            }
            RowGroup {
                LinkRow("Screen Time") { navigator.open(.settingsScreenTime) }
                LinkRow("What leaves the device") { navigator.open(.settingsLeaves) }
                ClaudeTodayRow()
                    .padding(.vertical, Space.m)
                    .frame(minHeight: Sizes.cardRow)
                    .rowRule()
            }
        }
    }
}

struct DataSettingsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        SettingsPage(title: "Your data") {
            RowGroup {
                if let saved = journal.account.recoveryKeySavedAt {
                    ValueRow("Recovery key", value: "Saved \(journal.dayWords(journal.days.day(containing: saved)))")
                } else {
                    LinkRow("Recovery key", value: "Not saved") { navigator.start(.recoveryKey) }
                }
            }
            RowGroup {
                if journal.backups != nil {
                    LinkRow("Save a backup", value: journal.backupSavedAt.map { "Last saved \(journal.dayWords(journal.days.day(containing: $0)))" }) { navigator.start(.backup) }
                    LinkRow("Restore from a backup") { navigator.start(.restore) }
                }
                LinkRow("Export my data") { navigator.start(.export) }
            }
        }
    }
}

/// What you track: the habits and Add a habit, Training, the Food switch, then the archived habits.
struct TrackingSettingsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @State private var offersCheckIns = false

    var body: some View {
        let archived = journal.habits.filter(\.archived)
        SettingsPage(title: "What you track") {
            RowGroup("Habits") {
                ForEach(journal.activeHabits, id: \.id) { row($0) }
            }
            AddButton("Add a habit") { navigator.start(.habitNew) }
            RowGroup {
                LinkRow("Training", value: journal.trainingProfile == nil ? "Not set up" : nil) {
                    if journal.trainingProfile == nil { navigator.start(.trainingSetup) } else { navigator.open(.trainingSettings) }
                }
            }
            RowGroup {
                SwitchRow("Food", on: food)
                if food.wrappedValue { LinkRow("Food settings") { navigator.open(.foodSettings) } }
            }
            RowGroup {
                SwitchRow("Mood", on: mood)
                if offersCheckIns {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("Turn on check-ins?").type(TypeScale.rowTitle)
                        Text("Moods asked at random moments are the baseline that shows what changes how you feel.").type(TypeScale.body, .muted)
                        AdaptiveRow(spacing: Space.xs) {
                            NeedAnswerButton("Not now") { offersCheckIns = false }
                            NeedAnswerButton("Turn on", filled: true) { Task { await turnOnCheckIns() } }
                        }
                    }
                    .padding(Space.m)
                    .card()
                    .padding(.vertical, Space.s)
                }
                if journal.tracksMood {
                    LinkRow("Check-ins", value: settings.checkInPace == .off ? "Off" : "On") { navigator.open(.settingsReminders) }
                }
            }
            .changes(on: offersCheckIns)
            if journal.habits.contains(where: { $0.strength != nil }) {
                RowGroup {
                    SwitchRow(
                        "What\u{2019}s still in you, on Today",
                        on: settings.binding(.stillInYouOnToday, offerIn: journal) { $0 ? "Shown on Today." : "Not shown on Today." })
                }
            }
            RowGroup {
                OlderNotesRow()
                LinkRow("Tidy your tags") { navigator.start(.tagTidy) }
            }
            if !archived.isEmpty {
                RowGroup("Archived") {
                    ForEach(archived, id: \.id) { row($0) }
                }
            }
        }
    }

    private func row(_ habit: Habit) -> some View {
        LinkRow(habit.name) { navigator.open(.habit(id: habit.id)) }
    }

    /// Turned on with no check-ins, it offers them.
    private var mood: Binding<Bool> {
        Binding(
            get: { journal.tracksMood },
            set: { on in
                journal.switchMood(on)
                offersCheckIns = on && settings.checkInPace == .off
            })
    }

    private func turnOnCheckIns() async {
        offersCheckIns = false
        if await notifier.permission() == .notAsked { _ = await notifier.ask() }
        settings.set([.checkInPace: .name(CheckInPace.three.rawValue)], words: "Check-ins 3 times a day.", offerIn: journal)
    }

    private var food: Binding<Bool> {
        Binding(
            get: { journal.chosen.contains(.food) },
            set: { on in Task { await journal.switchFood(on) } })
    }
}

/// A page one step inside Settings: Back to Settings, the page's name, then its rows.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page(navigator.settingsBack, back: { navigator.back() }) {
            Text(title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A setting that is on or off: its title, an optional state, the switch.
struct SwitchRow: View {
    let title: String
    let value: String?
    @Binding var on: Bool

    init(_ title: String, value: String? = nil, on: Binding<Bool>) {
        self.title = title
        self.value = value
        _on = on
    }

    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).type(TypeScale.cardRow).multilineTextAlignment(.leading)
                if let value { Text(value).type(TypeScale.body, .muted) }
            }
        }
        .toggleStyle(.theme)
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: Sizes.cardRow, alignment: .leading)
        .rowRule()
    }
}

extension SettingsModel {
    /// A switch's binding to an on-or-off key; each flip is offered in the Undo bar as `words(on)`.
    func binding(_ key: SettingKey, offerIn journal: JournalModel, words: @escaping (Bool) -> String) -> Binding<Bool> {
        Binding(get: { self.isOn(key) }, set: { self.set([key: .on($0)], words: words($0), offerIn: journal) })
    }
}

extension View {
    /// Draws the window in the theme chosen in Settings, Paper before sign-in, light or dark as chosen there, with
    /// Settings' Reduce motion on top of the system's. A theme with one brightness sets the system controls to it.
    func themed(following settings: SettingsModel?) -> some View {
        let theme = settings?.theme ?? .paper
        let motion = settings?.motion ?? .system
        let only = theme.brightnesses.count == 1 ? theme.brightnesses.first : nil
        return
            self
            .themed(theme, still: motion == .system ? nil : motion == .reduce)
            .appGlyphs()
            .preferredColorScheme(only.map { $0 == .dark ? ColorScheme.dark : .light } ?? settings?.appearance.scheme)
    }
}
