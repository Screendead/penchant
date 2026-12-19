#if DEBUG
    import Actions
    import Foundation

    /// Drives the live path without the screens, for checking it in the Simulator against the emulators. Debug builds
    /// only; started by `PENCHANT_WALK` in the launch environment (`SIMCTL_CHILD_PENCHANT_WALK` through simctl):
    /// `create` or `signin` (with `PENCHANT_WALK_EMAIL` and `PENCHANT_WALK_PASSWORD`), `empty` (the second-account
    /// page's "open a new, empty journal"), `habit` (makes "Coffee",
    /// finishes first run), `log` (one of the first habit), `state` (logs the
    /// habits and today's entries), `signout`. Steps run in order, comma separated, each after
    /// the phase it needs.
    @MainActor enum DebugWalk {
        static func start(_ app: AppModel) {
            let env = ProcessInfo.processInfo.environment
            guard let steps = env["PENCHANT_WALK"]?.split(separator: ",").map(String.init), !steps.isEmpty else {
                return
            }
            let email = env["PENCHANT_WALK_EMAIL"] ?? ""
            let password = env["PENCHANT_WALK_PASSWORD"] ?? ""
            Task {
                for step in steps {
                    say("walk: \(step) from \(app.phase)")
                    switch step {
                    case "create":
                        await until(app) { $0.phase == .signedOut }
                        say("walk: create ->", String(describing: await app.createAccount(email: email, password: password)))
                    case "signin":
                        await until(app) { $0.phase == .signedOut }
                        say("walk: signin ->", String(describing: await app.signIn(email: email, password: password)))
                    case "empty":
                        await until(app) { $0.phase == .secondAccount }
                        app.openEmptyJournal()
                    case "habit":
                        await until(app) { $0.phase == .firstRun || $0.phase == .ready }
                        let receipt = await app.journal?.run(
                            HabitCreate.self,
                            .init(name: "Coffee", unit: "item", unitLabel: "cups", unitSingular: "cup"), confirmed: true)
                        say("walk: habit ->", String(describing: receipt?.outcome))
                        if app.phase == .firstRun { app.finishFirstRun() }
                    case "log":
                        await until(app) { $0.phase == .ready && !($0.journal?.activeHabits.isEmpty ?? true) }
                        if let journal = app.journal, let habit = journal.activeHabits.first {
                            say("walk: log ->", String(describing: await journal.logOne(habit)?.outcome))
                        }
                    case "state":
                        await until(app) { $0.phase == .ready || $0.phase == .firstRun }
                        if let journal = app.journal {
                            await journal.firstLoad()
                            let today = journal.entries(on: journal.today)
                            say(
                                "walk: state -> \(app.phase), habits \(journal.habits.map(\.name)), today",
                                today.map { "\(journal.amount(of: $0)) of \(journal.habit($0.viceID)?.name ?? "?")" },
                                "pending \(journal.pending.count)")
                        }
                    case "signout":
                        await until(app) { $0.phase == .ready || $0.phase == .firstRun }
                        say("walk: signout ->", String(describing: await app.signOut()))
                    default: say("walk: unknown step \(step)")
                    }
                    try? await Task.sleep(for: .seconds(2))
                }
                say("walk: done in \(app.phase)")
            }
        }

        /// NSLog, so `log show` in the Simulator reads the walk.
        private static func say(_ items: Any...) { NSLog("%@", items.map { "\($0)" }.joined(separator: " ")) }

        private static func until(_ app: AppModel, _ ready: (AppModel) -> Bool) async {
            while !ready(app) { try? await Task.sleep(for: .milliseconds(200)) }
        }
    }
#endif
