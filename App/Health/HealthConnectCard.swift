import Kit
import SwiftUI

/// What a feature lacks from Apple Health, with Connect, placed beside the feature that needs `topic`. Once the
/// system's sheet is answered it says "Connected" and runs `connected`, so the feature refreshes without a second
/// tap. Nothing shows where Health is unavailable.
struct HealthConnectCard: View {
    let topic: HealthTopic
    var connected: () -> Void = {}
    @Environment(\.health) private var health
    @Environment(JournalModel.self) private var journal
    @State private var access: HealthAccess?

    var body: some View {
        if let access, access != .unavailable {
            VStack(alignment: .leading, spacing: Space.s) {
                Text(access == .connected ? "Connected" : HealthWords.needs(topic)).type(TypeScale.body)
                if access == .notAsked {
                    QuietButton("Connect", ink: .text) { Task { await connect() } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Color.clear.frame(height: 0).task { access = await health.access(topic, in: journal.healthFiles) }
        }
    }

    private func connect() async {
        let files = journal.healthFiles
        guard await health.connect(topic, in: files) else { return }
        access = .connected
        connected()
        await health.refresh(files)
    }
}

enum HealthWords {
    static func needs(_ topic: HealthTopic) -> String {
        switch topic {
        case .sleep: "This needs sleep from Apple Health"
        case .heart: "This needs heart rate from Apple Health"
        case .activity: "This needs steps from Apple Health"
        case .workouts: "This needs workouts from Apple Health"
        case .body: "Use your weight from Apple Health"
        case .mindful: "This needs mindful minutes from Apple Health"
        case .stateOfMind: "This needs State of Mind from Apple Health"
        case .cycle: "This needs cycle days from Apple Health"
        }
    }
}
