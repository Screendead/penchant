import CoachPhone
import FirebaseCore
import FirebaseFunctions
import Foundation
import Store

/// The coach's callables over Firebase, streamed. The only code that names a callable; `CoachClient` is its only
/// caller. A debug build calls the functions emulator, any other production.
struct LiveCoachCalls: CoachTransport {
    struct Emulator: Equatable {
        let host: String
        let port: Int
    }

    static let region = "europe-west2"
    /// Nil: the production functions.
    let emulator: Emulator?

    static var forThisBuild: LiveCoachCalls {
        #if DEBUG
            LiveCoachCalls(emulator: Emulator(host: "127.0.0.1", port: 5001))
        #else
            LiveCoachCalls(emulator: nil)
        #endif
    }

    private func functions() -> Functions? {
        // The emulator only on a `demo-` project and production only off one, as the store's setup does.
        guard let app = FirebaseApp.app(), let project = app.options.projectID,
            project.hasPrefix("demo-") == (emulator != nil)
        else { return nil }
        let functions = Functions.functions(app: app, region: Self.region)
        if let emulator { functions.useEmulator(withHost: emulator.host, port: emulator.port) }
        return functions
    }

    func turn(_ callable: CoachCallable, _ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                guard let functions = functions() else { return continuation.finish(throwing: TransportError.other("no_app")) }
                var call: Callable<TurnRequest, StreamResponse<WireEvent, WireEvent>> = functions.httpsCallable(callable.rawValue)
                // Past the functions' own limits (270 s and 360 s): the default 70 s cuts off a turn that writes two weeks.
                call.timeoutInterval = 370
                let started = Date()
                do {
                    for try await response in try call.stream(request) {
                        let wire: WireEvent
                        switch response {
                        case .message(let message): wire = message
                        case .result(let result): wire = result
                        }
                        if let event = wire.event { continuation.yield(event) }
                    }
                    Diag.event(.claudeCall, ["function": .reason(callable.rawValue), "ms": Self.since(started)])
                    continuation.finish()
                } catch {
                    if Task.isCancelled { return continuation.finish(throwing: CancellationError()) }
                    let failure = Self.failure(error)
                    let values: [String: DiagValue] = [
                        "function": .reason(callable.rawValue), "code": .reason(checking: Self.code(failure)),
                        "ms": Self.since(started),
                    ]
                    Diag.event(.claudeCallFailed, values)
                    Diag.event(.coachTurnFailed, values)
                    continuation.finish(throwing: failure)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func eraseAllowance() async throws {
        guard let functions = functions() else { throw TransportError.other("no_app") }
        do { _ = try await functions.httpsCallable("eraseAllowance").call() } catch { throw Self.failure(error) }
    }

    private static func since(_ start: Date) -> DiagValue { .milliseconds(Int(Date().timeIntervalSince(start) * 1000)) }

    private static func code(_ failure: TransportError) -> String {
        switch failure {
        case .offline: "offline"
        case .permissionDenied: "permissionDenied"
        case .unavailable: "unavailable"
        case .broken: "internal"
        case .deadline: "deadline"
        case .resourceExhausted: "resourceExhausted"
        case .other(let s): s
        }
    }

    private static func failure(_ error: Error) -> TransportError {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return .offline }
        guard ns.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: ns.code) else {
            return .other(ns.domain)
        }
        switch code {
        case .permissionDenied, .unauthenticated: return .permissionDenied
        case .unavailable: return .unavailable
        case .internal: return .broken
        case .deadlineExceeded: return .deadline
        case .resourceExhausted: return .resourceExhausted
        default: return .other("functions_\(code.rawValue)")
        }
    }
}
