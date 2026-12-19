import Kit
import SwiftUI

enum HealthRenders {
    @MainActor static var cases: [RenderCase] {
        return [
            RenderCase("health-connect") { _ in WeightFlow() },
            RenderCase("health-connected") { journal in
                FlowPage("Weight", content: { HealthConnectCard(topic: .body) })
                    .environment(\.health, PreviewHealth(connected: [.body], bodyMass: reading(journal)))
            },
            RenderCase("health-weight-reading") { journal in
                WeightFlow().environment(\.health, PreviewHealth(connected: [.body], bodyMass: reading(journal)))
            },
            RenderCase("health-weight-none") { _ in
                WeightFlow().environment(\.health, PreviewHealth(connected: [.body]))
            },
            RenderCase("health-sleep") { _ in
                FlowPage("Sleep", content: { HealthConnectCard(topic: .sleep) })
            },
        ]
    }

    @MainActor private static func reading(_ journal: JournalModel) -> BodyMassReading {
        BodyMassReading(kg: 81.6, at: journal.clock().addingTimeInterval(-2 * 3600))
    }
}
