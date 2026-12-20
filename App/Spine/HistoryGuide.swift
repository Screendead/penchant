import Store

/// History's pages in the app guide. The words are final: the guide is exported to one fixture the server caches,
/// so a change here is one change to that file, made by whoever holds the spine.
enum HistoryGuide {
    static var routes: [Route] {
        [.trendsViews, .trendsCompare, .trendsWhen, .trendsTriggers, .journal, .moodHistory, .stillInYou]
    }

    static var flows: [FlowRoute] { [.report(habitID: nil)] }

    static func places() -> [GuideEntry] {
        [
            GuideEntry(
                title: "History",
                asks: ["history", "trends", "my trends", "charts", "a chart", "graphs", "my average", "how much have i had"],
                body: "History opens on Trends: one habit over the last 30 days, its daily average and what's usual. Tap a bar to open that day. The rows under the chart lead to the habit's page, Ranges and views, Patterns, the Journal, Mood, Look back and a report.",
                target: .place(.history))
        ]
    }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .trendsViews:
            GuideEntry(
                title: "Ranges and views",
                asks: ["ranges", "all time", "the whole year", "90 days", "by week", "units", "spend", "what i spent", "all alcohol"],
                body: "History, then Ranges and views: 30 days, 90 days, 1 year or All time, by day or by week, as a count, units or spend, for one habit or a group such as all alcohol.",
                target: .route(route))
        case .trendsCompare:
            GuideEntry(
                title: "Compare",
                asks: ["compare", "compare habits", "mood on the chart", "weight on the chart", "sleep on the chart", "connect health"],
                body: "History, then Ranges and views, then Compare: up to three other habits, your mood, your weight or one Health measure on the same chart.",
                target: .route(route))
        case .trendsWhen:
            GuideEntry(
                title: "When it happens",
                asks: ["when it happens", "what time of day", "which days", "by weekday", "by hour", "the hour ring"],
                body: "History, then Ranges and views, then When it happens: the hours of the day and the days of the week a habit is logged on.",
                target: .route(route))
        case .trendsTriggers:
            GuideEntry(
                title: "What set it off",
                asks: ["what set it off", "triggers", "my triggers", "my tags", "why do i"],
                body: "History, then Ranges and views, then What set it off: your tagged entries by area, counted in entries.",
                target: .route(route))
        case .journal:
            GuideEntry(
                title: "Journal",
                asks: ["journal", "my notes", "search", "search my notes", "find a note", "find a day", "what i wrote"],
                body: "History, then Journal: every note you wrote, newest first. Search finds words in notes, feelings, a habit by name or a date such as 18 November.",
                target: .route(route))
        case .moodHistory:
            GuideEntry(
                title: "Mood history",
                asks: ["mood history", "my moods", "mood calendar", "mood map", "how have i been feeling"],
                body: "History, then Mood: the last two weeks in a sentence, the map of energy and pleasantness, a month as a calendar and each day's logs.",
                target: .route(route))
        case .stillInYou:
            GuideEntry(
                title: "What's still in you",
                asks: ["what's still in me", "still in you", "caffeine at bedtime", "how much caffeine", "how much alcohol is left", "what if i have a coffee"],
                body: "The caffeine and alcohol left over the 24 hours around now, with a range, your bedtime marked, and What if for a drink you have not had. It opens from a habit's page.",
                target: .route(route))
        case .historyDay, .habitEntries:
            // Each opens from the thing it shows: a bar on a chart, a habit's page.
            nil
        default: nil
        }
    }

    static func entry(_ flow: FlowRoute) -> GuideEntry? {
        switch flow {
        case .report:
            GuideEntry(
                title: "Make a report",
                asks: ["report", "make a report", "a report for my doctor", "a report for my gp", "share my numbers", "pdf"],
                body: "History, then Make a report: one page for the last 4 weeks to 12 months, with totals, the weekly table and a month grid. You see it before you share it.",
                target: .flow(flow))
        default: nil
        }
    }
}
