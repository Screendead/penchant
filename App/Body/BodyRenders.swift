import Engine
import SwiftUI

enum BodyRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("weight", seed: .fullDay) { _ in WeightScreen() },
            RenderCase("weight-empty", seed: .threeHabits) { _ in WeightScreen() },
            RenderCase("when-you-eat", seed: .switchBuild) { _ in WhenYouEatScreen() },
            RenderCase("need-weigh-in", seed: .fullDay) { _ in
                WeighInPage(done: {})
            },
        ]
    }
}
