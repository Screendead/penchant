import SwiftUI

enum FirstRunRenders {
    @MainActor static var cases: [RenderCase] {
        [RenderCase("first-run", seed: .firstRun, phase: .firstRun) { _ in RootView() }]
    }
}
