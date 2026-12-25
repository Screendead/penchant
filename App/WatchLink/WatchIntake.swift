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
    /// Handed on in this run for the open account and not yet finished.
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
    /// How long a message waits for its account to be open again.
    static let patience: TimeInterval = 7 * 86_400

    init(_ defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        waiting = (defaults.array(forKey: Self.waitingKey) as? [[String: Any]] ?? []).compactMap(WatchMessage.init(dictionary:))
            .filter { $0.at > now.timeIntervalSince1970 - Self.patience }
        taken = defaults.stringArray(forKey: Self.takenKey) ?? []
    }

    /// Nothing waits that the open account, or one not yet known, could take.
    var isEmpty: Bool { lock.withLock { !waiting.contains { !known || $0.uid == uid } } }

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
            // One handed on as its account closed was not run: it waits for that account again.
            if uid != self.uid { inHand = [] }
            self.uid = uid
            known = true
            return ready()
        }
    }

    /// `request` ran, was refused or is in the handoff file.
    func finished(_ request: ActionRequest) {
        lock.withLock {
            let op: WatchMessage.Op = request.kind == .log ? .log : .undo
            guard inHand.remove(Self.key(op, request.requestId)) != nil else { return }
            waiting.removeAll { $0.id == request.requestId && $0.op == op }
            taken.removeAll { $0 == request.requestId }
            if op == .log { taken = Array((taken + [request.requestId]).suffix(Self.takenLimit)) }
            save()
        }
    }

    func erased(_ uid: String) {
        lock.withLock {
            waiting.removeAll { $0.uid == uid }
            taken = []
            inHand = []
            save()
        }
    }

    private static func key(_ op: WatchMessage.Op, _ id: String) -> String { "\(op.rawValue) \(id)" }

    private func ready() -> [ActionRequest] {
        guard known, let uid else { return [] }
        let count = waiting.count
        var logs = Set(taken)
        waiting.removeAll { message in
            guard message.uid == uid else { return false }
            if message.op == .log {
                logs.insert(message.id)
                return false
            }
            return !logs.contains(message.id)
        }
        if waiting.count != count { save() }
        let next = waiting.filter { $0.uid == uid && inHand.insert(Self.key($0.op, $0.id)).inserted }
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
