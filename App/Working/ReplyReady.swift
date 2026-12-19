import Foundation

// Owner 3. What happens around a turn when the person is not looking at it.

/// "Your reply is ready": a local notification when a reply lands while the app is in the background, inside the
/// time iOS grants (about 24 s from leaving the screen); a later reply waits as `conversation.unseenReply`, which
/// Today shows as a strip line.
@MainActor enum ReplyReady {
    static func attach(_ conversation: ConversationModel, notifier: any Notifying) {}
}

/// Sends kept messages when the connection returns: by itself under ten minutes old, else on "Send now".
@MainActor enum WaitingSends {
    static func attach(_ conversation: ConversationModel, _ coach: CoachCenter) {}
}
