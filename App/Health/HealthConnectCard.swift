import Kit
import SwiftUI

/// "This needs sleep from Apple Health" with Connect, shown beside the feature that needs `topic`; "Connected"
/// once the system's sheet was answered, with `connected` run so the feature refreshes without a second tap.
struct HealthConnectCard: View {
    let topic: HealthTopic
    var connected: () -> Void = {}
    @Environment(\.health) private var health
    @State private var access: HealthAccess = .notAsked

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(access == .connected ? "Connected" : HealthWords.needs(topic)).type(TypeScale.body)
            if access == .notAsked {
                QuietButton("Connect", ink: .text) {
                    Task {
                        if await health.connect(topic) {
                            access = .connected
                            connected()
                        }
                    }
                }
            }
        }
        .task { access = await health.access(topic) }
    }
}

enum HealthWords {
    static func needs(_ topic: HealthTopic) -> String {
        switch topic {
        case .sleep: "This needs sleep from Apple Health"
        case .heart: "This needs heart rate from Apple Health"
        case .activity: "This needs steps from Apple Health"
        case .workouts: "This needs workouts from Apple Health"
        case .body: "This needs weight from Apple Health"
        case .mindful: "This needs mindful minutes from Apple Health"
        case .stateOfMind: "This needs State of Mind from Apple Health"
        case .cycle: "This needs cycle days from Apple Health"
        }
    }
}
