import Foundation
import UIKit
import Wire

/// The Watch's logs and undos from their arrival until the journal, or the handoff file, has them. WatchConnectivity
/// counts a message as delivered once the delegate returns, so each is on disk by then; one still here at the next
/// launch is handed on again. Ids and times only.
final class WatchIntake: @unchecked Sendable {
    private let lock = NSLock()
    private let defaults: UserDefaults
    private var waiting: [WatchMessage]
    /// Handed on in this run and not yet finished.
    private var inHand: Set<String> = []
    /// Logs already run, newest last: a second delivery is not run again, and an undo is run only for one of these. A
    /// delete for an entry that never arrived would be refused and shown as a failure.
    private var taken: [String]
    /// The account the app is open on, nil when signed out; `known` once the app has said either.
    private var uid: String?
    private var known = false

    private static let waitingKey = "watch.waiting"
    private static let takenKey = "watch.taken"
    private static let takenLimit = 200

    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        waiting = (defaults.array(forKey: Self.waitingKey) as? [[String: Any]] ?? []).compactMap(WatchMessage.init(dictionary:))
        taken = defaults.stringArray(forKey: Self.takenKey) ?? []
    }

    var isEmpty: Bool { lock.withLock { waiting.isEmpty } }

    /// Keeps `message` and gives back whatever can be handed on now.
    func receive(_ message: WatchMessage) -> [ActionRequest] {
        lock.withLock {
            let again = waiting.contains { $0.id == message.id && $0.op == message.op }
            guard !again, message.op == .undo || !taken.contains(message.id) else { return [] }
            waiting.append(message)
            save()
            return ready()
        }
    }

    func signedIn(as uid: String?) -> [ActionRequest] {
        lock.withLock {
            self.uid = uid
            known = true
            return ready()
        }
    }

    /// `request` ran, was refused or is in the handoff file.
    func finished(_ request: ActionRequest) {
        lock.withLock {
            let op: WatchMessage.Op = request.kind == .log ? .log : .undo
            waiting.removeAll { $0.id == request.requestId && $0.op == op }
            inHand.remove(Self.key(op, request.requestId))
            taken.removeAll { $0 == request.requestId }
            if op == .log { taken = Array((taken + [request.requestId]).suffix(Self.takenLimit)) }
            save()
        }
    }

    private static func key(_ op: WatchMessage.Op, _ id: String) -> String { "\(op.rawValue) \(id)" }

    private func ready() -> [ActionRequest] {
        guard known else { return [] }
        let count = waiting.count
        // The Watch showed another account, or none is open.
        waiting.removeAll { $0.uid != uid }
        var logs = Set(taken)
        waiting.removeAll { message in
            if message.op == .log {
                logs.insert(message.id)
                return false
            }
            return !logs.contains(message.id)
        }
        if waiting.count != count { save() }
        let next = waiting.filter { inHand.insert(Self.key($0.op, $0.id)).inserted }
        return next.compactMap { PhoneWatchLink.request($0, uid: uid) }
    }

    private func save() {
        defaults.set(waiting.map(\.dictionary), forKey: Self.waitingKey)
        defaults.set(taken, forKey: Self.takenKey)
    }
}

/// Keeps the app running in the background while anything from the Watch is still being saved.
@MainActor enum WatchWake {
    private static var count = 0
    private static var task = UIBackgroundTaskIdentifier.invalid

    static func begin() {
        count += 1
        guard task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "watch") { end(all: true) }
    }

    static func end(all: Bool = false) {
        count = all ? 0 : max(0, count - 1)
        guard count == 0, task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
