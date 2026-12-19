import SwiftUI

enum CoachRenders {
    @MainActor static var cases: [RenderCase] {
        [RenderCase("coach") { _ in ConversationScreen() }]
    }
}
