import Actions
import Kit
import Store
import SwiftUI

// Settings' pages beyond the first. Each row reads and writes `SettingsModel` by its `SettingKey`.

struct AppearanceSettingsScreen: View {
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal

    var body: some View {
        SettingsPage(title: "Appearance") {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Theme.all) { theme in
                    ChoiceRow(theme.name, selected: settings.theme.id == theme.id) {
                        settings.set([.theme: .name(theme.id)], words: "\(theme.name) theme.", offerIn: journal)
                    }
                }
            }
            .padding(.top, Space.xxl)
            SwitchRow(
                "Reduce motion",
                on: settings.binding(.reduceMotion, offerIn: journal) { $0 ? "Reduce motion on." : "Reduce motion off." })
                .padding(.top, Space.xl)
        }
    }
}

/// Units and Sign out, asking first when changes have not reached the server.
struct YouSettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal
    @State private var unsynced: Int?
    @State private var busy = false
    @State private var problem: String?
    @State private var choosingUnits = false

    init(unsynced: Int? = nil) { _unsynced = State(initialValue: unsynced) }

    var body: some View {
        Group {
            if let unsynced {
                question(unsynced)
            } else if choosingUnits {
                units
            } else {
                page
            }
        }
        .changes(on: unsynced)
        .changes(on: choosingUnits)
    }

    private var page: some View {
        SettingsPage(title: "You") {
            VStack(spacing: 0) {
                LinkRow("Units", value: settings.units == .pounds ? "Pounds" : "Kilograms") { choosingUnits = true }
                LinkRow("Sign out", chevron: false) { signOut(discarding: false) }
                    .disabled(busy)
            }
            .padding(.top, Space.xxl)
            ProblemLine(text: problem)
        }
    }

    private var units: some View {
        FlowPage("Units", back: { choosingUnits = false }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([MassUnits.kilograms, .pounds], id: \.self) { unit in
                    ChoiceRow(unit == .pounds ? "Pounds" : "Kilograms", selected: settings.units == unit) {
                        let words = unit == .pounds ? "Weights in pounds." : "Weights in kilograms."
                        settings.set([.units: .name(unit.rawValue)], words: words, offerIn: journal)
                        choosingUnits = false
                    }
                }
            }
        }
    }

    private func question(_ count: Int) -> some View {
        FlowPage(
            count == 1 ? "Sign out and lose 1 change?" : "Sign out and lose \(count) changes?",
            back: { unsynced = nil },
            primary: FlowAction("Stay signed in") { unsynced = nil },
            secondary: FlowAction("Sign out and lose them", enabled: !busy) { signOut(discarding: true) }
        )
    }

    private func signOut(discarding: Bool) {
        busy = true
        problem = nil
        Task {
            let failure = await app.signOut(discardUnsynced: discarding)
            busy = false
            switch failure {
            case nil: break
            case .unsynced(let count): unsynced = count
            case .failed:
                unsynced = nil
                problem = "Couldn't sign out. Try again."
            }
        }
    }
}

struct PrivacySettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal

    var body: some View {
        SettingsPage(title: "Privacy") {
            VStack(alignment: .leading, spacing: Space.s) {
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
                Text("The error's type and where it happened in the app. Never what you typed or logged.")
                    .type(TypeScale.body, .muted)
                LinkRow("What leaves the device") { navigator.open(.settingsLeaves) }
                ClaudeTodayRow()
            }
            .padding(.top, Space.xxl)
        }
    }
}

struct DataSettingsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        SettingsPage(title: "Your data") {
            VStack(spacing: 0) {
                if let saved = journal.account.recoveryKeySavedAt {
                    LinkRow("Recovery key", value: "Saved \(journal.dayWords(journal.days.day(containing: saved)))", chevron: false) {}
                        .disabled(true)
                } else {
                    LinkRow("Recovery key", value: "Not saved") { navigator.start(.needs) }
                }
                if journal.backups != nil {
                    LinkRow("Save a backup") { navigator.start(.backup) }
                    LinkRow("Restore from a backup") { navigator.start(.restore) }
                }
            }
            .padding(.top, Space.xxl)
        }
    }
}

/// What you track: each habit (its page), Add a habit, then the archived ones.
struct TrackingSettingsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let archived = journal.habits.filter(\.archived)
        SettingsPage(title: "What you track") {
            VStack(spacing: 0) {
                ForEach(journal.activeHabits, id: \.id) { row($0) }
                LinkRow("Add a habit") { navigator.start(.habitNew) }
                LinkRow("Training") {
                    if journal.trainingProfile == nil { navigator.start(.trainingSetup) } else { navigator.open(.trainingSettings) }
                }
                SwitchRow("Food", on: food)
            }
            .padding(.top, Space.xxl)
            if !archived.isEmpty {
                Text("Archived").type(TypeScale.label, .muted)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Space.xxl)
                VStack(spacing: 0) {
                    ForEach(archived, id: \.id) { row($0) }
                }
                .padding(.top, Space.s)
            }
        }
    }

    private func row(_ habit: Habit) -> some View {
        LinkRow(habit.name) { navigator.open(.habit(id: habit.id)) }
    }

    private var food: Binding<Bool> {
        Binding(
            get: { journal.chosen.contains(.food) },
            set: { on in Task { await journal.run(AreasSet.self, .init(area: .food, on: on)) } })
    }
}

struct AboutSettingsScreen: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        SettingsPage(title: "About") {
            VStack(spacing: 0) {
                LinkRow("Version", value: version, chevron: false) {}.disabled(true)
            }
            .padding(.top, Space.xxl)
        }
    }
}

/// A page one step inside Settings: Back to Settings, the page's name, then its rows.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Settings", back: { navigator.back() }) {
            Text(title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A setting that is on or off: its title, an optional state, the switch, a hairline under it.
struct SwitchRow: View {
    let title: String
    let value: String?
    @Binding var on: Bool
    @Environment(\.look) private var look

    init(_ title: String, value: String? = nil, on: Binding<Bool>) {
        self.title = title
        self.value = value
        _on = on
    }

    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                if let value { Text(value).type(TypeScale.body, .muted) }
            }
        }
        .tint(look.palette.accent.color)
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
    }
}

extension SettingsModel {
    /// A switch's binding to an on-or-off key; each flip is offered in the Undo bar as `words(on)`.
    func binding(_ key: SettingKey, offerIn journal: JournalModel, words: @escaping (Bool) -> String) -> Binding<Bool> {
        Binding(get: { self.isOn(key) }, set: { self.set([key: .on($0)], words: words($0), offerIn: journal) })
    }
}

extension View {
    /// Draws the window in the theme chosen in Settings, Paper before sign-in, with Settings' Reduce motion on top
    /// of the system's. A theme with one brightness sets the system controls to it.
    func themed(following settings: SettingsModel?) -> some View {
        let theme = settings?.theme ?? .paper
        let reduce = settings?.isOn(.reduceMotion) ?? false
        let only = theme.brightnesses.count == 1 ? theme.brightnesses.first : nil
        return
            self
            .transformEnvironment(\.look) { look in
                if reduce && !look.reduceMotion {
                    look = Look(theme: look.theme, brightness: look.brightness, faces: look.faces, reduceMotion: true)
                }
            }
            .themed(theme)
            .preferredColorScheme(only.map { $0 == .dark ? ColorScheme.dark : .light })
    }
}
