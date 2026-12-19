import SwiftUI

enum MealRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("meal-what", seed: .switchBuild) { _ in MealFlow(day: PreviewJournal.today) },
        ]
    }
}
