import Store

/// The switch build's pages in the app guide. Each owner fills in the entry for its own routes; a nil entry keeps
/// a page out of the guide.
enum SwitchGuide {
    static var routes: [Route] {
        [.settingsScreenTime, .trainingPlan, .trainingProgress, .trainingSettings, .trainingAbout, .foods, .nutritionGoals]
    }

    static func flows(today: DayKey) -> [FlowRoute] {
        [.meal(day: today), .foodEdit(id: nil), .foodAnswers, .trainingSetup, .startWeek, .player, .screenTimeSetup,
            .plannedSession(ref: ""), .addSession]
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .trainingPlan:
            GuideEntry(
                title: "Your training plan", asks: ["training plan", "my plan", "this week's sessions", "next week"],
                body: "Training › This week. A day a row, this week and next. Tap a session to move it, skip it or change it.",
                target: .route(route))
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
        case .plannedSession:
            GuideEntry(
                title: "Today's session",
                asks: ["today's session", "my session", "move a session", "skip a session", "swap an exercise", "do it today"],
                body: "Tap the session on Today or Training to start it. Its page has Move it, Skip it, Do it today, Swap an exercise and Change a step.",
                target: nil)
        case .addSession:
            GuideEntry(
                title: "Add a session", asks: ["add a session", "add a walk", "add a run", "add a stretch"],
                body: "Training › This week › Add a session. A walk, a run or a stretch on any of the next seven days.",
                target: .flow(flow))
        default: nil
        }
    }
}
