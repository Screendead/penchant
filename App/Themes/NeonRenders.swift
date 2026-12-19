import Kit
import SwiftUI

enum NeonRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("neon-today", theme: .neon) { _ in Placed(.today) { RootView() } },
            RenderCase("neon-coach", theme: .neon) { _ in RootView() },
            RenderCase("neon-flow-page", theme: .neon) { _ in SpineRenders.flowPage },
        ]
    }
}
