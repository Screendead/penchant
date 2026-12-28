import Actions
import Engine
import Foundation
import Store

/// One thing the app can do, as the guide answers it (`coach-brain.md` 3.4).
struct GuideEntry: Equatable, Sendable {
    let title: String
    /// Phrases a question may use for it.
    let asks: [String]
    let body: String
    let target: BlockTarget?
}

/// The app guide, generated from what the build has: every `Route` and `FlowRoute`, the `SettingKey` registry and
/// the action catalogue's entry points, so it never describes a screen that is not there.
enum AppGuide {
    /// One route of each kind, so the exhaustive switches below cover every case.
    static var routes: [Route] {
        [.habit(id: ""), .settings, .settingsReminders, .settingsAppearance, .settingsTracking, .settingsYou,
            .settingsPrivacy, .settingsLeaves, .settingsData, .settingsAbout] + SwitchGuide.routes + HistoryGuide.routes
            + MealPlanGuide.routes + AccountGuide.routes + PatternsGuide.routes + PhotosGuide.routes
    }

    static func flows(today: DayKey) -> [FlowRoute] {
        [.log(day: today), .logHabit(id: "", day: today), .entryEdit(id: ""), .entryNote(id: ""), .habitNew, .habitEdit(id: ""),
            .habitLine(id: ""), .needs, .mood(entryID: nil), .moodEdit(id: ""), .urge(habitID: nil),
            .stillThere(urgeID: ""), .checkIn(promptID: ""), .dayNote(day: today), .weight, .workout,
            .label(.log(day: today)), .backup, .restore, .consent, .tagTidy] + SwitchGuide.flows(today: today)
            + HistoryGuide.flows + MealPlanGuide.flows(today: today) + AccountGuide.flows + PatternsGuide.flows(today: today)
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .settingsScreenTime, .trainingPlan, .trainingProgress, .lifts, .lift, .medals, .trainingSettings, .trainingAbout, .sessionLog,
            .foodDay, .foods, .food, .nutritionGoals, .mealGuide, .foodTrends:
            SwitchGuide.entry(route)
        case .trendsCompare, .trendsWhen, .trendsTriggers, .historyDay, .habitEntries, .journal,
            .moodHistory, .stillInYou:
            HistoryGuide.entry(route)
        case .kitchen, .mealWeek, .recipe, .shopping, .weight, .whenYouEat, .foodSettings, .household, .householdShare,
            .children, .child:
            MealPlanGuide.entry(route)
        case .settingsAppLock, .settingsLicences, .settingsDiagnostics: AccountGuide.entry(route)
        case .patterns, .lookBack, .year, .letter: PatternsGuide.entry(route)
        case .photos, .bodyPhotos: PhotosGuide.entry(route)
        case .habit:
            // A habit's page needs a habit; the guide points at Today, where each one opens.
            GuideEntry(
                title: "A habit's page", asks: ["habit page", "a habit", "habit history"],
                body: "Tap a habit's row on Today. Its page has today's count, its last 30 days, every entry, its line and Edit, where the food or drink that goes in with each tap is set.",
                target: .place(.today))
        case .settings:
            GuideEntry(
                title: "Settings", asks: ["settings", "preferences"],
                body: "Settings has You, Privacy, Reminders, Appearance, What you track, Your data and About.", target: .route(.settings))
        case .settingsReminders:
            GuideEntry(
                title: "Reminders", asks: ["reminders", "notifications", "check-ins", "bedtime", "weigh-in day"],
                body: "Check-ins, mood prompts, Still there? reminders, bedtime and the weigh-in day.",
                target: .route(.settingsReminders))
        case .settingsAppearance:
            GuideEntry(
                title: "Appearance", asks: ["appearance", "theme", "dark mode", "reduce motion"],
                body: "The theme and reduce motion.", target: .route(.settingsAppearance))
        case .settingsTracking:
            GuideEntry(
                title: "What you track",
                asks: ["what you track", "my habits", "archived habits", "add a habit", "food tab", "hide food"],
                body: "Each habit, archived ones included, Add a habit, Training, and Food, which puts Food in the bar.",
                target: .route(.settingsTracking))
        case .settingsYou:
            GuideEntry(
                title: "You", asks: ["you", "units", "pounds", "kilograms", "account", "my account", "my email"],
                body: "Your email, units, App lock, Sign out and Delete account.",
                target: .route(.settingsYou))
        case .settingsPrivacy:
            GuideEntry(
                title: "Privacy", asks: ["privacy", "crash reports", "what leaves my phone"],
                body: "Crash reports, and what leaves the phone.", target: .route(.settingsPrivacy))
        case .settingsLeaves:
            GuideEntry(
                title: "What leaves the device", asks: ["what leaves the device", "what does claude read", "what is sent"],
                body: "What your coach may read, and what it has read.", target: .route(.settingsLeaves))
        case .settingsData:
            GuideEntry(
                title: "Your data", asks: ["your data", "data", "recovery key"],
                body: "Your recovery key, Save a backup, Restore from a backup and Export my data.", target: .route(.settingsData))
        case .settingsAbout:
            GuideEntry(
                title: "About", asks: ["about", "version"], body: "The version and build, Licences and Diagnostics.",
                target: .route(.settingsAbout))
        }
    }

    static func entry(_ flow: FlowRoute) -> GuideEntry? {
        switch flow {
        case .meal, .mealEdit, .foodEdit, .foodAnswers, .trainingSetup, .startWeek, .sessionPreview, .player,
            .sessionFeedback, .morningCheck, .screenTimeSetup, .plannedSession, .addSession:
            SwitchGuide.entry(flow)
        // The coach's questions open from the card that asked them, a photo from where it is shown.
        case .planDay, .coachQuestions, .photo: nil
        case .report: HistoryGuide.entry(flow)
        case .kitchenItem, .planSlot, .dinners, .dinnerTime, .shop, .householdStart, .householdJoin, .householdLeave,
            .childEdit, .ladderStep, .weighIn, .supermarket, .householdPair:
            MealPlanGuide.entry(flow)
        case .export, .deleteAccount, .changeEmail, .debugBundle: AccountGuide.entry(flow)
        // Your data's entry answers "recovery key".
        case .recoveryKey: nil
        case .week, .markDate, .letterWrite, .connectCalendar: PatternsGuide.entry(flow)
        case .log:
            GuideEntry(
                title: "Log something", asks: ["log", "log something", "add an entry", "the log button"],
                body: "Tap Log at the bottom, then a habit. Or type it here: “2 coffees”.", target: .flow(flow))
        case .logHabit, .entryEdit, .entryNote, .habitEdit, .habitLine, .moodEdit, .stillThere, .urgeEdit, .checkIn, .checkInMood, .entryFood, .entryFoodChange, .foodCounts, .earlierDays:
            // Each opens from the thing it changes: a habit row, an entry, a mood, a reminder.
            nil
        case .habitNew:
            GuideEntry(
                title: "Add a habit", asks: ["add a habit", "new habit", "track something new", "a new habit"],
                body: "Give it a name and a unit. It joins Today and the Log button.", target: .flow(flow))
        case .needs:
            GuideEntry(
                title: "Today's things", asks: ["needs", "today's things", "what's due"],
                body: "Check-ins, Still there? and days with gaps, one page each.", target: .flow(flow))
        case .mood:
            GuideEntry(
                title: "Log a mood", asks: ["mood", "log a mood", "a mood", "feelings", "the mood wheel"],
                body: "Touch where you are on the wheel. Out from the middle is stronger.", target: .flow(flow))
        case .urge:
            GuideEntry(
                title: "Log an urge", asks: ["urge", "an urge", "a craving", "cravings", "log an urge"],
                body: "Pick the habit and how strong it was. Urges never count in your totals.",
                target: .flow(flow))
        case .dayNote:
            GuideEntry(
                title: "A note for the day", asks: ["note", "day note", "a note", "add a note"],
                body: "One note per day, under the dial on Today.", target: .flow(flow))
        case .weight:
            GuideEntry(
                title: "Log your weight", asks: ["weight", "log weight", "weigh in", "my weight"],
                body: "Type it here (“82.4 kg”) or use Log › Something else › Weight.", target: .flow(flow))
        case .workout:
            GuideEntry(
                title: "Log a workout", asks: ["workout", "log a workout", "exercise", "a workout"],
                body: "The kind, when it started and how many minutes.", target: .flow(flow))
        case .label:
            GuideEntry(
                title: "Read a label", asks: ["label", "read a label", "scan a label", "scan a can"],
                body: "Take a photo of a drink's or a food's label, or choose one. Claude reads its name, its size and its figures, and you log it from there. The photo isn't kept.",
                target: .flow(flow))
        case .backup:
            GuideEntry(
                title: "Save a backup", asks: ["backup", "save a backup", "back up", "back up my journal"],
                body: "One sealed file of your journal. Keep it somewhere other than this phone.", target: .flow(flow))
        case .restore:
            GuideEntry(
                title: "Restore from a backup", asks: ["restore", "restore a backup", "restore my journal"],
                body: "Pick the file and type your recovery key. The account must be empty.", target: .flow(flow))
        case .consent:
            GuideEntry(
                title: "Let your coach read your journal", asks: ["let the coach read", "turn on claude", "coach consent"],
                body: "Choose what your coach may read.", target: .flow(flow))
        case .tagTidy:
            GuideEntry(
                title: "Tidy your tags", asks: ["tidy my tags", "tidy tags", "merge tags"],
                body: "Merges tags that mean the same.", target: .flow(flow))
        }
    }

    static func entry(_ key: SettingKey) -> GuideEntry {
        // Each named as its row is; `asks` holds what people call it.
        let (name, called): (String, [String]) =
            switch key {
            case .moodPrompts: ("Ask how you feel after a log", ["mood prompts"])
            case .morningChecks: ("How you feel the morning after", ["the morning-after question"])
            case .stillThereReminders: ("“Still there?” after an urge", ["still there? reminders"])
            case .weighInDay: ("Weigh-in", ["weigh-in day"])
            default: (SettingWords.name(key), [])
            }
        let route = key.route
        let page = entry(route)?.title ?? "Settings"
        return GuideEntry(
            title: name, asks: [name.lowercased()] + called, body: "\(name) is in Settings › \(page).", target: .route(route))
    }

    /// A habit's switch. Its route on the wire is a habit's page, which the coach fills with the habit asked about.
    static let healthWrite = GuideEntry(
        title: "Write a habit to Apple Health",
        asks: ["apple health", "write to apple health", "write to health", "stop writing to health", "health writing"],
        body: "Tap the habit on Today, then Edit: Write to Apple Health. For a habit with a strength, on this phone: how many drinks, or mg of caffeine. Only you can turn it on or off.",
        target: .route(.habit(id: "")))

    static func places() -> [GuideEntry] {
        [
            GuideEntry(
                title: "Today", asks: ["today", "the dial", "home"],
                body: "The day's dial, a row per habit and the trends strip.", target: .place(.today)),
            GuideEntry(
                title: "Coach", asks: ["coach", "chat"],
                body: "Type or say what you had, send a photo, ask a count, or change a setting.", target: .coach),
        ] + SwitchGuide.places() + HistoryGuide.places()
    }

    @MainActor static var entries: [GuideEntry] { entries(today: DayModel(timeZone: .current).day(containing: Date())) }

    @MainActor static func entries(today: DayKey) -> [GuideEntry] {
        var out = places() + (routes + SwitchGuide.dayRoutes(today: today)).compactMap { entry($0) } + [ProgressGuide.record]
            + flows(today: today).compactMap { entry($0) } + AccountGuide.rows + [healthWrite]
        let titles = Set(out.map(\.title))
        out += SettingKey.allCases.map(entry).filter { !titles.contains($0.title) }
        return out
    }

    /// Where each action a screen starts is explained: its catalogue route id and the guide entry that covers it.
    static let entryPointTitles: [String: String] = [
        "checkIn": "Today's things", "day.note": "A note for the day", "entry": "A habit's page",
        "entry.delete": "A habit's page", "finding.setLine": "A habit's page", "firstRun.habits": "Add a habit",
        "habit": "A habit's page", "habit.edit": "A habit's page", "habit.line": "A habit's page",
        "log.chooser": "Log something", "log.habit.mood": "Log a mood", "log.mood": "Log a mood",
        "log.somethingElse.note": "A note for the day", "log.urge": "Log an urge", "log.weight": "Log your weight",
        "log.whatWasGoingOn": "Log something", "log.workout": "Log a workout", "mood.edit": "Log a mood",
        "settings.habits": "Add a habit", "settings.habits.add": "Add a habit", "today.habitRow": "Today",
        "undoBar": "Log something", "urge.row": "Log an urge", "training.plan": "Your training plan",
        "sessionPreview": "Today's session",
        "foods": "Saved foods", "food.day": "The day's food", "log.meal": "Log a meal",
        "food.kitchen": "Kitchen", "kitchenItem": "Kitchen", "food.week": "The week's meals",
        "food.shopping": "Shopping list", "log.shop": "Log a shop", "food.settings": "Food settings",
        "food.dinners": "Who cooks and when", "children": "Children", "household": "Household",
        "household.share": "What you share", "household.start": "Start a household",
        "history.patterns": "Patterns", "history.lookBack": "Look back", "history.markDate": "Mark a date",
        "week": "Your week", "letter.write": "A letter", "coach.photos": "Photos you've sent",
    ]

    /// Catalogue route ids with no guide entry; the coverage test expects none.
    @MainActor static var uncoveredEntryPoints: [String] {
        let titles = Set(entries.map(\.title))
        return Catalogue.infos.flatMap(\.entryPoints).compactMap {
            guard case .route(let id) = $0 else { return nil }
            return entryPointTitles[id].map(titles.contains) == true ? nil : id
        }
    }

    static let leads = ["how do i ", "how can i ", "how to ", "where do i ", "where can i ", "where is ", "where are ", "where's "]

    /// "Where is" or "how do I" with the whole of a name the guide knows. Advice ("how do I lose weight") and figures
    /// ("what's my weight") are not in the guide.
    @MainActor static func answer(_ question: String) -> GuideEntry? {
        guard let lead = leads.first(where: question.hasPrefix) else { return nil }
        // No habit is named, so the phone opens Today, where each habit is.
        func linked(_ e: GuideEntry) -> GuideEntry {
            guard e.target == healthWrite.target else { return e }
            return GuideEntry(title: e.title, asks: e.asks, body: e.body, target: .place(.today))
        }
        var rest = String(question.dropFirst(lead.count))
        let all = entries
        func named() -> GuideEntry? { all.first { $0.asks.contains(rest) || $0.title.lowercased() == rest } }
        if let entry = named() { return linked(entry) }
        for verb in ["turn off ", "turn on ", "change ", "find ", "see ", "open ", "use ", "set ", "the ", "my ", "a "]
        where rest.hasPrefix(verb) {
            rest = String(rest.dropFirst(verb.count))
            if let entry = named() { return linked(entry) }
        }
        return nil
    }

    // MARK: For the server

    /// The guide as `talk.general`'s cached system block reads it: `{entries: [{title, asks, body, route}]}`. Byte
    /// for byte the same on any day, or the server's cache misses; `route` is null where no wire route exists.
    @MainActor static func export(today: DayKey) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        let items = entries(today: today).map { ExportEntry(title: $0.title, asks: $0.asks, body: $0.body, route: $0.target.flatMap(wireRoute)) }
        return (try? encoder.encode(["entries": items])) ?? Data()
    }

    private struct ExportEntry: Encodable {
        let title: String
        let asks: [String]
        let body: String
        let route: String?

        enum CodingKeys: CodingKey { case title, asks, body, route }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(title, forKey: .title)
            try c.encode(asks, forKey: .asks)
            try c.encode(body, forKey: .body)
            try c.encode(route, forKey: .route)
        }
    }

    /// The route constant a `link` or `flow` block names on the wire (`CoachCaps.routes`); nil where there is none.
    static func wireRoute(_ target: BlockTarget) -> String? {
        switch target {
        case .place(.today): "today"
        case .coach: "coach"
        case .place(.training): "training"
        case .place(.food): "food"
        case .place(.history): "history"
        case .route(let route): wireRoute(route)
        case .flow(let flow): wireRoute(flow)
        case .day: nil
        }
    }

    static func wireRoute(_ route: Route) -> String {
        switch route {
        case .habit: "habit"
        case .settings: "settings"
        case .settingsReminders: "settings.reminders"
        case .settingsAppearance: "settings.appearance"
        case .settingsTracking: "settings.tracking"
        case .settingsYou: "settings.you"
        case .settingsPrivacy: "settings.privacy"
        case .settingsLeaves: "settings.leaves"
        case .settingsData: "settings.data"
        case .settingsAbout: "settings.about"
        case .settingsScreenTime: "settings.screenTime"
        case .trainingPlan: "training.plan"
        case .trainingProgress, .lifts, .lift, .medals: "training.progress"
        case .trainingSettings: "training.settings"
        case .trainingAbout: "training.about"
        case .sessionLog: "session.log"
        case .foodDay: "food.day"
        case .foods, .food: "foods"
        case .nutritionGoals, .mealGuide: "food.goals"
        case .foodTrends: "food.trends"
        case .trendsCompare: "history.compare"
        case .trendsWhen: "history.when"
        case .trendsTriggers: "history.triggers"
        case .historyDay: "history.day"
        case .habitEntries: "habit.entries"
        case .journal: "history.journal"
        case .moodHistory: "history.mood"
        case .stillInYou: "history.stillInYou"
        case .kitchen: "food.kitchen"
        case .mealWeek: "food.week"
        case .recipe: "food.recipe"
        case .shopping: "food.shopping"
        case .weight: "food.weight"
        case .whenYouEat: "food.whenYouEat"
        case .foodSettings: "food.settings"
        case .household: "household"
        case .householdShare: "household.share"
        case .children: "children"
        case .child: "child"
        case .settingsAppLock: "settings.appLock"
        case .settingsLicences: "settings.licences"
        case .settingsDiagnostics: "settings.diagnostics"
        case .patterns: "history.patterns"
        case .lookBack: "history.lookBack"
        case .year: "history.year"
        case .letter: "history.letter"
        case .photos: "coach.photos"
        case .bodyPhotos: "training.photos"
        }
    }

    static func wireRoute(_ flow: FlowRoute) -> String? {
        switch flow {
        case .log: "log"
        case .consent: "consent"
        case .tagTidy: "tagTidy"
        case .meal: "log.meal"
        case .trainingSetup: "training.setup"
        case .player: "session.player"
        case .screenTimeSetup: "screenTime.setup"
        case .foodAnswers: "food.answers"
        case .report: "report"
        case .shop: "log.shop"
        case .dinners: "food.dinners"
        case .householdStart: "household.start"
        case .householdJoin: "household.join"
        case .export: "export"
        case .week: "week"
        case .letterWrite: "letter.write"
        case .markDate: "history.markDate"
        case .connectCalendar: nil
        case .deleteAccount, .changeEmail, .debugBundle, .recoveryKey: nil
        case .kitchenItem, .planSlot, .dinnerTime, .supermarket, .householdPair, .householdLeave, .childEdit, .ladderStep: nil
        case .mealEdit, .foodEdit, .startWeek, .sessionPreview, .sessionFeedback, .morningCheck, .plannedSession,
            .addSession, .planDay, .coachQuestions, .photo:
            nil
        case .logHabit, .entryEdit, .entryNote, .habitNew, .habitEdit, .habitLine, .needs, .mood, .moodEdit, .urge, .stillThere,
            .urgeEdit, .checkIn, .checkInMood, .entryFood, .entryFoodChange, .foodCounts, .earlierDays, .dayNote, .weight, .weighIn, .workout, .label, .backup, .restore:
            nil
        }
    }

    /// A wire route back to where it goes. `habit` needs its habit, so the caller resolves it.
    static func target(named name: String, today: DayKey) -> BlockTarget? {
        let candidates: [BlockTarget] =
            [.place(.today), .coach, .place(.history), .place(.training), .place(.food), .flow(.log(day: today)),
                .flow(.consent), .flow(.tagTidy)] + (SwitchGuide.flows(today: today) + HistoryGuide.flows + MealPlanGuide.flows(today: today) + AccountGuide.flows + PatternsGuide.flows(today: today)).map { .flow($0) }
            + (routes + SwitchGuide.dayRoutes(today: today)).filter { if case .habit = $0 { false } else { true } }
                .map { .route($0) }
        return candidates.first { wireRoute($0) == name }
    }
}
