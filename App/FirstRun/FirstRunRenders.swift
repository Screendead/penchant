import SwiftUI

enum FirstRunRenders {
    @MainActor static var cases: [RenderCase] {
        let picked = Set(HabitPreset.all.filter { ["Coffee", "Wine", "Vape"].contains($0.name) })
        return [
            RenderCase("first-run", seed: .firstRun, phase: .firstRun) { _ in RootView() },
            RenderCase("first-run-habits", seed: .firstRun, phase: .firstRun) { _ in FirstRunFlow(page: 1) },
            RenderCase("first-run-habits-picked", seed: .firstRun, phase: .firstRun) { _ in
                FirstRunFlow(page: 1, picked: picked)
            },
            RenderCase("first-run-done", seed: .firstRun, phase: .firstRun) { _ in FirstRunFlow(page: 2) },
        ]
    }
}
