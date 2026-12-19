import Kit
import SwiftUI

enum HealthRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("health-connect") { _ in
                FlowPage("Weight", content: { HealthConnectCard(topic: .body) })
            },
            RenderCase("health-connected") { _ in
                FlowPage("Weight", content: { HealthConnectCard(topic: .body) })
                    .environment(\.health, PreviewHealth(connected: [.body], bodyMass: BodyMassReading(kg: 82, at: .now)))
            },
        ]
    }
}
