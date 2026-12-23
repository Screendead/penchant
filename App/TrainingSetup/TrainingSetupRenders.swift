import Store
import SwiftUI

enum TrainingSetupRenders {
    @MainActor static var cases: [RenderCase] {
        let set = SetupAnswers.self
        return [
            RenderCase("training-setup") { _ in TrainingSetupFlow() },
            RenderCase("training-setup-kit") { _ in
                var a = set.init()
                a.goal = .stronger
                a.places = [.home, .gym]
                a.kit = ["Dumbbells", "Barbell", "Squat rack"]
                return TrainingSetupFlow(start: .kit, answers: a)
            },
            RenderCase("training-setup-when") { _ in
                var a = set.init()
                a.goal = .move
                return TrainingSetupFlow(start: .when, answers: a)
            },
            RenderCase("training-setup-level") { _ in TrainingSetupFlow(start: .level) },
            RenderCase("training-setup-born") { _ in TrainingSetupFlow(start: .born) },
            RenderCase("training-settings", seed: .switchBuild) { _ in TrainingSettingsScreen() },
            RenderCase("training-loads", seed: .switchBuild) { _ in TrainingSettingsScreen(editing: .loads) },
            RenderCase("training-about", seed: .switchBuild) { _ in AboutYouScreen() },
            RenderCase("training-about-body", seed: .switchBuild) { _ in AboutYouScreen(asking: "body.sex") },
        ]
    }
}
