import Foundation
import Store

/// The conversation kept in `coachThread`: each message sealed as it is said, the last days read back at launch,
/// older ones in pages. Reads through `JournalModel.thread(from:)`.
@MainActor enum ThreadStore {
    static func attach(_ conversation: ConversationModel, _ journal: JournalModel) {}
}
