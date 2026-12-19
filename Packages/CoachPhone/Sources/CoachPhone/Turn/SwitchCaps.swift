extension CoachCaps {
    /// The switch build's block types, each added by its owner in the change that draws it: `meal`, `aim`,
    /// `planPreview`, `sessionPreview`, `progress`.
    public static let switchBlocks: [String] = ["meal"]

    /// The switch build's route constants, each added by its owner in the change that builds the page:
    /// `training`, `food`, `training.plan`, `training.progress`, `training.settings`, `training.about`,
    /// `training.setup`, `session.player`, `food.day`, `foods`, `food.goals`, `food.answers`, `log.meal`,
    /// `settings.screenTime`, `screenTime.setup`.
    public static let switchRoutes: [String] = [
        "log.meal", "food", "food.day", "foods", "food.goals", "training.progress", "training.plan",
    ]
}
