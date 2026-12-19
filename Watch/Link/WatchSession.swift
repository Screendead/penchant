import Foundation
import Wire

/// The Watch's end of WatchConnectivity: takes the phone's application context into the model and `WatchFiles`,
/// and sends logs, undos and check-in answers.
final class WatchSession: WatchSending, @unchecked Sendable {
    static let shared = WatchSession()

    @MainActor func start(into model: WatchModel) {}

    func send(_ message: WatchMessage) {}
    func send(_ answer: WatchCheckInAnswer) async -> Bool { false }
    func cancel(id: String) -> Bool { false }
}
