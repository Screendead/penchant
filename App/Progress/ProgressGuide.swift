/// Progress and the record in the app guide.
enum ProgressGuide {
    static let progress = GuideEntry(
        title: "Progress",
        asks: ["progress", "my progress", "training history", "my lifts", "lifts", "weekly grades", "past sessions"],
        body: "Training › Progress: weeks kept in a row, sessions you owe, your lifts, weekly grades, medals and every session.",
        target: .route(.trainingProgress))

    static let record = GuideEntry(
        title: "Medals and weeks kept",
        asks: ["medals", "my medals", "streak", "my streak", "weeks in a row", "owed", "owed sessions", "what i owe"],
        body: "Progress shows your weeks kept in a row, anything you owe, and your medals. A medal is never taken away.",
        target: .route(.trainingProgress))
}
