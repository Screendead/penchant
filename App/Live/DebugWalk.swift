#if DEBUG
    import Actions
    import Foundation

    /// Drives the live path without the screens, for checking it in the Simulator against the emulators. Debug builds
    /// only; started by `PENCHANT_WALK` in the launch environment (`SIMCTL_CHILD_PENCHANT_WALK` through simctl):
    /// `create` or `signin` (with `PENCHANT_WALK_EMAIL` and `PENCHANT_WALK_PASSWORD`), `empty` (the second-account
    /// page's "open a new, empty journal"), `habit` (makes "Coffee",
    /// finishes first run), `log` (one of the first habit), `state` (logs the
    /// habits and today's entries), `history` (once Wine and Beer exist: drinks on the 1st to 18th of last month
    /// and this one, a few more this month, for the M3 clip's question), `switchday` (saved foods and a training plan
    /// for the switch-day clip), `signout`. Steps run in order, comma
    /// separated, each after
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
                    case "history":
                        await until(app) {
                            $0.phase == .ready && Set($0.journal?.activeHabits.map(\.name) ?? []).isSuperset(of: ["Wine", "Beer"])
                        }
                        if let journal = app.journal { say("walk: history ->", await history(journal)) }
                    case "switchday":
                        await until(app) { $0.phase == .ready }
                        if let journal = app.journal { say("walk: switchday ->", await switchDay(journal)) }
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

        /// Wine on days not divisible by 3, beer on the rest, at 19:00, for the 1st to 18th of last month and this
        /// month; this month adds two glasses of wine and one beer: 18 drinks against 21.
        private static func history(_ journal: JournalModel) async -> String {
            let calendar = Calendar.current
            guard let wine = journal.activeHabits.first(where: { $0.name == "Wine" }),
                let beer = journal.activeHabits.first(where: { $0.name == "Beer" }),
                let thisMonth = calendar.dateInterval(of: .month, for: Date())?.start,
                let lastMonth = calendar.date(byAdding: .month, value: -1, to: thisMonth)
            else { return "no habits" }
            var logged = 0
            for (start, extra) in [(lastMonth, [Int: String]()), (thisMonth, [5: "Wine", 12: "Wine", 16: "Beer"])] {
                for day in 1...18 {
                    guard let at = calendar.date(byAdding: DateComponents(day: day - 1, hour: 19), to: start), at < Date()
                    else { continue }
                    var habits = [day % 3 == 0 ? beer : wine]
                    if let more = extra[day] { habits.append(more == "Wine" ? wine : beer) }
                    for habit in habits {
                        let receipt = await journal.run(
                            EntryLog.self, .init(habitId: habit.id, quantity: 1, at: at), via: .sheet, confirmed: true)
                        if receipt?.outcome == .applied { logged += 1 }
                    }
                }
            }
            journal.dismissOffer()
            return "\(logged) entries"
        }

        /// The switch-day clip's ground: Egg and Toast saved with a serving each, so a typed meal of them has figures,
        /// and a programme from week 1 (daily) with today among its days, so Training has a session to start today.
        private static func switchDay(_ journal: JournalModel) async -> String {
            let foods: [FoodSave.Input] = [
                .init(
                    name: "Egg", figures: .init(unit: "g", basis: 100, nutrients: ["kcal": 143, "proteinG": 12.6, "fatG": 9.5]),
                    serving: 50),
                .init(
                    name: "Toast",
                    figures: .init(unit: "g", basis: 100, nutrients: ["kcal": 265, "proteinG": 9, "carbG": 49, "fatG": 3.2]),
                    serving: 40),
            ]
            var saved = 0
            for input in foods {
                if await journal.run(FoodSave.self, input, confirmed: true)?.outcome == .applied { saved += 1 }
            }
            let today = Int64(journal.days.weekday(journal.today))
            let profile = TrainingSetProfile.Input(
                weekdays: Array(Set([1, 3, 5, today])).sorted(), trainAtMinute: 18 * 60, equipment: [], cardio: .walking,
                birthYear: 1990, startWeek: 1)
            let plan = await journal.run(TrainingSetProfile.self, profile, confirmed: true)
            journal.dismissOffer()
            return "\(saved) foods, profile \(String(describing: plan?.outcome))"
        }

        /// NSLog, so `log show` in the Simulator reads the walk.
        private static func say(_ items: Any...) { NSLog("%@", items.map { "\($0)" }.joined(separator: " ")) }

        private static func until(_ app: AppModel, _ ready: (AppModel) -> Bool) async {
            while !ready(app) { try? await Task.sleep(for: .milliseconds(200)) }
        }
    }
#endif
