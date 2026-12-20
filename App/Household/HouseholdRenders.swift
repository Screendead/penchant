import SwiftUI

enum HouseholdRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("household", seed: .mealWeek) { _ in HouseholdScreen() },
            RenderCase("household-none", seed: .mealWeekAlone) { _ in HouseholdScreen() },
            RenderCase("household-share", seed: .mealWeek) { _ in HouseholdShareScreen() },
            RenderCase("household-start", seed: .mealWeekAlone) { _ in HouseholdStartFlow() },
            RenderCase("household-join", seed: .mealWeekAlone) { _ in HouseholdJoinFlow() },
            RenderCase("household-leave", seed: .mealWeek) { _ in HouseholdLeaveFlow() },
        ]
    }
}
