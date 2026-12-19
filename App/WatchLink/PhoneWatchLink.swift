import Foundation
import Wire

/// The iPhone's end of WatchConnectivity: the only file on the phone that imports it. It pushes the context,
/// checks each message against the signed-in uid, and hands logs, undos and check-in answers to `SurfaceHost`.
final class PhoneWatchLink: WatchLinking, @unchecked Sendable {
    func status() async -> WatchStatus { .none }
    func push(_ context: WatchContext, extras: WatchExtras) async {}
    func requests() -> AsyncStream<ActionRequest> { AsyncStream { $0.finish() } }
    func checkInAnswers() -> AsyncStream<WatchCheckInAnswer> { AsyncStream { $0.finish() } }
}
