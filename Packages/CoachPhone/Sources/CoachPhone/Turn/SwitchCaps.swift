extension CoachCaps {
    /// Food's and training's blocks.
    public static let switchBlocks: [String] = ["meal", "aim", "planPreview", "sessionPreview", "progress"]

    /// Food's and training's route constants.
    public static let switchRoutes: [String] = [
        "log.meal", "food", "food.day", "foods", "food.goals", "food.answers", "food.trends", "training", "training.progress",
        "training.plan", "training.settings", "training.about", "training.setup", "settings.screenTime",
    ]

    /// `acts1`: this build applies every action of its catalogue from a talk reply and answers every `look_up` part.
    /// `tables2`: its question database holds meals, sessions and weigh-ins. `tables3`: and what each habit costs. `photos1`: it keeps the photos it sends, sends up
    /// to six a message and answers `see_photos`. `moves1`: a turn it gave to one ability may be answered by another.
    public static let abilities: [String] = ["acts1", "tables2", "tables3", "photos1", "moves1"]
    /// Every photo sent, and those of the person's body side by side.
    public static let photoRoutes: [String] = ["coach.photos", "training.photos"]
    /// The parts that hold a message's own photos. The server's carry holds none, so each later round brings them again.
    public static let photoParts: Set<String> = ["foodPhotos", "trainPhotos"]
}
