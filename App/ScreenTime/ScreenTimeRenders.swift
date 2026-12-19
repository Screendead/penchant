import SwiftUI

enum ScreenTimeRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("screen-time-setup") { _ in ScreenTimeSetupFlow() },
        ]
    }
}
