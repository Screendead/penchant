import Foundation
import SwiftUI
import Wire

/// Whether to mention a Watch at all: with none paired, or no Penchant on it, the app never does.
struct WatchStatus: Equatable, Sendable {
    var paired = false
    var appInstalled = false

    static let none = WatchStatus()
    var present: Bool { paired && appInstalled }
}

/// The iPhone's end of WatchConnectivity. `PhoneWatchLink` in `App/WatchLink` is the only code that imports it.
protocol WatchLinking: Sendable {
    func status() async -> WatchStatus
    /// Replaces the Watch's application context: `context` under its version 1 key, `extras` under new keys.
    func push(_ context: WatchContext, extras: WatchExtras) async
    /// Logs and undos from the wrist, already checked against the signed-in uid.
    func requests() -> AsyncStream<ActionRequest>
    func checkInAnswers() -> AsyncStream<WatchCheckInAnswer>
}

/// A Watch that sends nothing and remembers the last context pushed.
actor PreviewWatchLink: WatchLinking {
    private let fixed: WatchStatus
    private(set) var pushed: (context: WatchContext, extras: WatchExtras)?

    init(status: WatchStatus = .none) { fixed = status }

    func status() -> WatchStatus { fixed }
    func push(_ context: WatchContext, extras: WatchExtras) { pushed = (context, extras) }
    nonisolated func requests() -> AsyncStream<ActionRequest> { AsyncStream { $0.finish() } }
    nonisolated func checkInAnswers() -> AsyncStream<WatchCheckInAnswer> { AsyncStream { $0.finish() } }
}

extension EnvironmentValues {
    @Entry var watchLink: any WatchLinking = PreviewWatchLink()
}
