extension CoachCaps {
    /// Food's and training's blocks.
    public static let switchBlocks: [String] = ["meal", "aim", "planPreview", "sessionPreview", "progress"]

    /// Food's and training's route constants.
    public static let switchRoutes: [String] = [
        "log.meal", "food", "food.day", "foods", "food.goals", "food.answers", "food.trends", "training", "training.progress",
        "training.plan", "training.settings", "training.about", "training.setup", "settings.screenTime",
    ]

    /// `acts1`: this build applies every action of its catalogue from a talk reply and answers every `look_up` part.
    /// `tables2`: its question database holds meals, sessions and weigh-ins.
    public static let abilities: [String] = ["acts1", "tables2"]
}
