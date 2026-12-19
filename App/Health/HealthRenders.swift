import Kit
import SwiftUI

enum HealthRenders {
    @MainActor static var cases: [RenderCase] {
        let reading = BodyMassReading(kg: 81.6, at: .now.addingTimeInterval(-2 * 3600))
        return [
            RenderCase("health-connect") { _ in WeightFlow() },
            RenderCase("health-connected") { _ in
                FlowPage("Weight", content: { HealthConnectCard(topic: .body) })
                    .environment(\.health, PreviewHealth(connected: [.body], bodyMass: reading))
            },
            RenderCase("health-weight-reading") { _ in
                WeightFlow().environment(\.health, PreviewHealth(connected: [.body], bodyMass: reading))
            },
            RenderCase("health-weight-none") { _ in
                WeightFlow().environment(\.health, PreviewHealth(connected: [.body]))
            },
            RenderCase("health-sleep") { _ in
                FlowPage("Sleep", content: { HealthConnectCard(topic: .sleep) })
            },
        ]
    }
}
