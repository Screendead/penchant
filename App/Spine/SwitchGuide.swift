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

    /// Routes that carry a day; the guide names today's, and the wire route is the same on any day.
    static func dayRoutes(today: DayKey) -> [Route] { [.foodDay(today)] }

    static func places() -> [GuideEntry] {
        [
            GuideEntry(
                title: "Food", asks: ["food page", "food place", "my food", "protein today"],
                body: "Today's meals and protein, Log a meal, the day, saved foods and goals. Put Food in the bar from Settings, then What you track.",
                target: .place(.food))
        ]
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .foodDay:
            GuideEntry(
                title: "The day's food",
                asks: ["day's food", "what i ate today", "calories today", "energy today", "nutrients", "vitamins"],
                body: "Food, then The day: energy and protein against your aim, each meal, and each nutrient with how much of it is known.",
                target: .route(route))
        case .foods:
            GuideEntry(
                title: "Saved foods",
                asks: ["saved foods", "my foods", "save a food", "add a food", "change a food", "delete a food"],
                body: "Food, then Saved foods. Add a food by hand or from a label; tap one to change its figures or delete it.",
                target: .route(route))
        case .nutritionGoals:
            GuideEntry(
                title: "Food goals",
                asks: ["protein aim", "protein goal", "nutrition goals", "food goals", "meal guide", "how much protein"],
                body: "Food, then Goals: your protein aim and the rest of the meal guide for your goal, each with why.",
                target: .route(route))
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
