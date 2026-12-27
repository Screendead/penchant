import Actions
import Foundation
import Store

/// Two of Settings' choices belong to the account's training profile, which every phone and the coach read: the unit loads
/// are in, and whether a session reminds. The profile's word stands on this phone, and a change made here goes to it.
@MainActor enum TrainingPrefs {
    private struct Pair: Equatable {
        var pounds: Bool
        var reminds: Bool
    }

    static func attach(_ journal: JournalModel, _ settings: SettingsModel, defaults: UserDefaults = .standard) {
        let key = "training.prefs.joined.\(journal.uid)"
        var profile: Pair?
        Task { [weak journal, weak settings] in
            await journal?.recordsLoaded()
            follow(settle: .milliseconds(300)) { [weak journal, weak settings] in
                guard let journal, let settings else { return false }
                _ = (journal.trainingProfile?.liftsInPounds, journal.trainingProfile?.notify, settings.revision)
                return true
            } then: { [weak journal, weak settings] in
                guard let journal, let settings, let p = journal.trainingProfile else { return }
                let stored = Pair(pounds: p.liftsInPounds, reminds: p.notify)
                var here = Pair(pounds: settings.units == .pounds, reminds: settings.isOn(.sessionReminders))
                if profile != stored {
                    // Chosen on this phone before the two were joined: it goes to the profile once.
                    let chose = !defaults.bool(forKey: key)
                    defaults.set(true, forKey: key)
                    let first = profile == nil
                    profile = stored
                    if !(first && chose && settings.values[.units] != nil), here.pounds != stored.pounds {
                        settings.set(.units, .name((stored.pounds ? MassUnits.pounds : .kilograms).rawValue))
                    }
                    if !(first && chose && settings.values[.sessionReminders] != nil), here.reminds != stored.reminds {
                        settings.set(.sessionReminders, .on(stored.reminds))
                    }
                    here = Pair(pounds: settings.units == .pounds, reminds: settings.isOn(.sessionReminders))
                }
                guard here != stored else { return }
                profile = here
                Task {
                    var input = TrainingSetProfile.Input()
                    if here.pounds != stored.pounds { input.pounds = here.pounds }
                    if here.reminds != stored.reminds { input.notify = here.reminds }
                    _ = try? await journal.runner.run(TrainingSetProfile.self, input, ctx: journal.context(via: .sheet), confirmed: true)
                }
            }
        }
    }
}
