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
            RowGroup {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(Theme.all) { theme in
                        ChoiceRow(theme.name, selected: settings.theme.id == theme.id) {
                            settings.set([.theme: .name(theme.id)], words: "\(theme.name) theme.", offerIn: journal)
                        }
                    }
                }
            }
            RowGroup {
                SwitchRow(
                    "Reduce motion",
                    on: settings.binding(.reduceMotion, offerIn: journal) { $0 ? "Reduce motion on." : "Reduce motion off." })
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
                LinkRow("What leaves the device") { navigator.open(.settingsLeaves) }
                ClaudeTodayRow()
                    .padding(.vertical, Space.m)
                    .frame(minHeight: ChoiceRow.height)
                    .overlay(alignment: .bottom) { LineRule() }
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
                    LinkRow("Save a backup") { navigator.start(.backup) }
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
            .appGlyphs()
            .preferredColorScheme(only.map { $0 == .dark ? ColorScheme.dark : .light })
    }
}
