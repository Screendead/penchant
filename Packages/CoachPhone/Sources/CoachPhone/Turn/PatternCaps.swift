extension CoachCaps {
    /// M6's route constants: Patterns, Look back, the year, the weekly card's flow, the letter's confirm and Mark a
    /// date. A saved letter and the calendar ask have none: a `letter` block opens the first, a Need the second.
    public static let patternRoutes: [String] = [
        "history.patterns", "history.lookBack", "history.year", "week", "letter.write", "history.markDate",
    ]
    /// This build applies `marker.add`, `marker.remove` and `callIt.guess` from a talk reply, and sends the parts
    /// they name (`parts.markers`, `parts.findings`, `parts.descriptions`, `parts.letters`, habit ids).
    public static let patternActions: [String] = ["patterns1"]
}
