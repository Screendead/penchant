import SwiftUI

enum TodayRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("today") { _ in RootView() },
            RenderCase("today-empty", seed: .emptyDay) { _ in RootView() },
        ]
    }
}
