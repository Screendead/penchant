import Engine
import SwiftUI

enum BodyRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("weight-page", seed: .fullDay) { _ in WeightScreen() },
            RenderCase("weight-page-empty", seed: .threeHabits) { _ in WeightScreen() },
            RenderCase("when-you-eat", seed: .switchBuild) { _ in WhenYouEatScreen() },
            RenderCase("need-weigh-in", seed: .fullDay) { _ in
                WeighInPage(done: {})
            },
        ]
    }
}
