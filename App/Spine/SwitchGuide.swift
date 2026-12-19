import Store

/// The switch build's pages in the app guide. Each owner fills in the entry for its own routes; a nil entry keeps
/// a page out of the guide.
enum SwitchGuide {
    static var routes: [Route] {
        [.settingsScreenTime, .trainingPlan, .trainingProgress, .trainingSettings, .trainingAbout, .foods, .nutritionGoals]
    }

    static func flows(today: DayKey) -> [FlowRoute] {
        [.meal(day: today), .foodEdit(id: nil), .foodAnswers, .trainingSetup, .startWeek, .player, .screenTimeSetup]
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .trainingProgress: ProgressGuide.progress
        default: nil
        }
    }
    static func entry(_ flow: FlowRoute) -> GuideEntry? {
        switch flow {
        case .meal:
            GuideEntry(
                title: "Log a meal", asks: ["log a meal", "log food", "what i ate", "breakfast", "lunch", "dinner"],
                body: "Tap Log, then Something else, then A meal. Type it, pick a recent one or read a label.",
                target: .flow(flow))
        default: nil
        }
    }
}
