import SwiftUI

enum SayRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("say-input-bar") { _ in InputBar(text: .constant(""), send: { _, _ in }).padding() },
            RenderCase("say-input-heard") { _ in
                InputBar(text: .constant("two coffees and a 7 for mood"), send: { _, _ in }).padding()
            },
        ]
    }
}
