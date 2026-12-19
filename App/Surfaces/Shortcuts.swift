import AppIntents

/// The phrases Siri and Spotlight know. "Ask Penchant" and "Tell my coach" are cut.
struct PenchantShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogHabitIntent(),
            phrases: ["Log \(\.$habit) in \(.applicationName)", "Log one in \(.applicationName)"],
            shortTitle: "Log a habit", systemImageName: "plus")
    }
}
