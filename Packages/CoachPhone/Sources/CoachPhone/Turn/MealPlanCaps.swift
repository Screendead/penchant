extension CoachCaps {
    /// The meal plan's and the household's route constants (M7b).
    public static let mealPlanRoutes: [String] = [
        "food.kitchen", "food.week", "food.shopping", "food.weight", "food.whenYouEat", "food.settings", "household",
        "household.share", "household.start", "household.join", "children", "log.shop", "food.dinners",
    ]
    /// The meal plan's blocks: `mealDays`, the days a plan the person asked for covers.
    public static let mealPlanBlocks: [String] = ["mealDays"]
    /// This build applies the meal plan, kitchen and child actions; switch builds before it send `route.food` alone.
    public static let mealPlanActions: [String] = ["meals1"]
}
