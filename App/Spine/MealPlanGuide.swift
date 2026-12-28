import Store

/// The meal plan's and the household's pages in the app guide (M7b). The words are final: the guide is exported to
/// one fixture the server caches, so a change here is one change to that file, made by whoever holds the spine.
enum MealPlanGuide {
    static var routes: [Route] {
        [.kitchen, .mealWeek, .shopping, .weight, .whenYouEat, .foodSettings, .household, .householdShare, .children]
    }

    static func flows(today: DayKey) -> [FlowRoute] {
        [.shop(id: nil), .dinners(week: today.adding(days: -weekday(today))), .dinnerTime, .householdStart, .householdJoin,
            .kitchenItem(id: nil)]
    }

    /// 0 for Monday; the engine's `weekdayIndex`, which this target cannot see without importing it.
    private static func weekday(_ day: DayKey) -> Int {
        let n = DayKey(year: 1970, month: 1, day: 1)!.days(to: day) + 3
        return ((n % 7) + 7) % 7
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .kitchen:
            GuideEntry(
                title: "Kitchen",
                asks: ["kitchen", "what's in the fridge", "the fridge", "the freezer", "the cupboard", "add to the kitchen", "use first"],
                body: "Food, then Kitchen: what is in the fridge, the freezer and the cupboard, with what to use first. Add an item by hand or tell me what you bought.",
                target: .route(route))
        case .mealWeek:
            GuideEntry(
                title: "The week's meals",
                asks: ["meal plan", "the week", "this week's dinners", "what's for dinner", "plan dinners", "i had this"],
                body: "Food, then Meals this week: every planned meal, each day against its energy and protein, this week or next. Tap a meal for its recipe; I had this logs your portion now and takes it out of the kitchen. Add a dinner chooses a dish. Ask me to plan meals for any days.",
                target: .route(route))
        case .shopping:
            GuideEntry(
                title: "Shopping list",
                asks: ["shopping", "shopping list", "what to buy", "add to the shopping list", "the shop", "my supermarket", "next week's shopping"],
                body: "Food, then Shopping: what this week's or next week's meals need that the kitchen doesn't hold, and anything you add. Ticking a line puts it in the kitchen. Choose Your supermarket there and each line gets a button that searches that shop for it.",
                target: .route(route))
        case .weight:
            GuideEntry(
                title: "Weight",
                asks: ["weight", "my weight", "weigh-ins", "weight trend", "body fat"],
                body: "Food, then Weight: your weigh-ins and the trend over 1 month, 3 months, 1 year or all. Tap a weigh-in to correct its weight, tape or date, or delete it. Log one from Log, then Weight. Choose a weigh-in day in Settings, then Reminders.",
                target: .route(route))
        case .whenYouEat:
            GuideEntry(
                title: "When you eat",
                asks: ["when i eat", "when do i eat", "eating times", "late eating", "my first meal", "my last meal"],
                body: "Food, then When you eat: your usual first and last meal over the last 28 days, and how many nights you ate after 22:00.",
                target: .route(route))
        case .foodSettings:
            GuideEntry(
                title: "Food settings",
                asks: ["food settings", "dinner time", "food setup"],
                body: "Settings, then What you track, then Food settings: about you, the dinner time, your supermarket, your household and children.",
                target: .route(route))
        case .household:
            GuideEntry(
                title: "Household",
                asks: ["household", "share with my partner", "share the kitchen", "leave the household", "invite my partner"],
                body: "Settings, then What you track, then Food settings, then Household: two people share one kitchen, plan and children. Start one, invite with a code, or leave. Only you can start, join or leave; I can open the page.",
                target: .route(route))
        case .householdShare:
            GuideEntry(
                title: "What you share",
                asks: ["what i share", "what my partner sees", "sharing", "share my calendar"],
                body: "Household, then What you share: diet and allergies, nutrition targets, cooking, and your calendar's evening busy times. Each is off until you turn it on.",
                target: .route(route))
        case .children:
            GuideEntry(
                title: "Children",
                asks: ["children", "my child", "add a child", "allergies", "milk ladder", "ladder step"],
                body: "Settings, then What you track, then Food settings, then Children: each child's allergies, milk-ladder step, snacks and dislikes. Allergies and the ladder step are set there by you and nowhere else.",
                target: .route(route))
        case .recipe, .child:
            // Each opens from the thing it shows: a day of the week, a child's row.
            nil
        default: nil
        }
    }

    static func entry(_ flow: FlowRoute) -> GuideEntry? {
        switch flow {
        case .shop:
            GuideEntry(
                title: "Log a shop",
                asks: ["log a shop", "food spend", "what i spent on food", "a receipt", "the food shop"],
                body: "Food, then Shopping, then Log a shop: the total, typed or read from a receipt on this iPhone. The week's shops and their total show on Shopping.",
                target: .flow(flow))
        case .dinners:
            GuideEntry(
                title: "Who cooks and when",
                asks: ["who cooks", "who's cooking", "add dinners to my calendar", "prep time", "save me a portion"],
                body: "Food, then Meals this week, then Who cooks and when: each dinner with who cooks, when, and who eats, then Add to calendar.",
                target: .flow(flow))
        case .householdStart:
            GuideEntry(
                title: "Start a household", asks: ["start a household", "invite code", "pair phones"],
                body: "Choose what you share, then show the code to the other person. It lasts 15 minutes on screen.",
                target: .flow(flow))
        case .householdJoin:
            GuideEntry(
                title: "Join a household", asks: ["join a household", "scan the code", "type the code"],
                body: "Scan the code on the other phone, or type it.", target: .flow(flow))
        case .dinnerTime, .kitchenItem, .planSlot, .householdLeave, .childEdit, .ladderStep:
            // Each opens from the row it changes.
            nil
        default: nil
        }
    }
}
