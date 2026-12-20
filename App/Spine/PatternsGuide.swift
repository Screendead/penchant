import Engine
import Store

/// M6's pages in the app guide. The words are final: the guide is exported to one fixture the server caches, so a
/// change here is one change to that file, made by whoever holds the spine.
enum PatternsGuide {
    static var routes: [Route] { [.patterns(habitID: nil), .lookBack, .year(nil)] }

    static func flows(today: DayKey) -> [FlowRoute] {
        [.week(today.monday.adding(days: -7)), .letterWrite(nil), .markDate(habitID: nil), .connectCalendar]
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .patterns:
            GuideEntry(
                title: "Patterns",
                asks: ["patterns", "findings", "insights", "what your journal shows", "what changed", "what leads to", "which day do i"],
                body: "History, then Patterns: what your journal shows about each habit, and what changed and when.",
                target: .route(.patterns(habitID: nil)))
        case .lookBack:
            GuideEntry(
                title: "Look back",
                asks: ["look back", "letters", "saved letters", "my letters", "marked dates", "past weeks"],
                body: "History, then Look back: your year, your letters, past weeks and the dates you marked.",
                target: .route(route))
        case .year:
            GuideEntry(
                title: "Your year", asks: ["your year", "my year", "the year", "year in review"],
                body: "History, then Look back, then your year: the year in cards, made on this phone.",
                target: .route(.year(nil)))
        default: nil
        }
    }

    static func entry(_ flow: FlowRoute) -> GuideEntry? {
        switch flow {
        case .week:
            GuideEntry(
                title: "Your week",
                asks: ["my week", "your week", "weekly review", "last week", "the weekly card", "call it", "guess this week"],
                body: "Each finished week gets a card from Sunday evening: each habit against its usual, your training, and Call it, where you guess this week's total as a range. It waits on Today until you open it.",
                target: .flow(flow))
        case .letterWrite:
            GuideEntry(
                title: "A letter",
                asks: ["letter", "a letter", "write a letter", "write my year", "a letter about my year"],
                body: "History, then Look back, then Write a letter: a few hundred words from your coach about 1, 3, 6 or 12 months, or this year. You see what would be sent before anything is.",
                target: .flow(.letterWrite(nil)))
        case .markDate:
            GuideEntry(
                title: "Mark a date", asks: ["mark a date", "a marked date", "life event", "new job"],
                body: "History, then Look back, then Mark a date: a day and a name. Each habit then shows its four weeks before and after.",
                target: .flow(.markDate(habitID: nil)))
        case .connectCalendar:
            GuideEntry(
                title: "Connect your calendar", asks: ["calendar", "connect my calendar", "connect calendar", "busy days"],
                body: "Penchant reads when you are busy, never what an event is. It asks when a pattern or a meal plan needs it.",
                target: .flow(flow))
        default: nil
        }
    }
}
