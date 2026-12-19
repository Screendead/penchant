import SwiftUI

enum SayRenders {
    @MainActor static var cases: [RenderCase] {
        [RenderCase("say-input-bar") { _ in InputBar(text: .constant(""), send: { _, _ in }).padding() }]
    }
}
