import CoachPhone
import SwiftUI

enum ConsentRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("consent-card") { _ in
                Threaded([.person("why are my Thursdays so heavy?"), .coach(.consent)]) { Shell() }
            },
            RenderCase("consent-page") { _ in ConsentFlow() },
            RenderCase("consent-areas") { _ in ConsentFlow(choosing: true) },
            RenderCase("consent-area-gate") { _ in
                Threaded([.person("what do my notes say about Fridays?"), .coach(.gate(.area([.notes], messageID: "")))]) { Shell() }
            },
            RenderCase("consent-what-leaves") { _ in Consented { WhatLeavesScreen() } },
        ]
    }
}
