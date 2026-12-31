import Foundation
import Store

/// What the server refused this launch, in a plain file the Mac copies off after it installs a build. A console held
/// on the app would show the same, and closes the app when it lets go. Collection names and Firestore's codes only: the
/// file is not sealed.
final class LaunchCheck: @unchecked Sendable {
    private struct Held: Encodable {
        let build: String
        let at: Int
        var faults: [String: Int] = [:]
    }

    static let file = URL.cachesDirectory.appending(path: "launch-check.json")

    private let lock = NSLock()
    private var held: Held

    init(build: String, now: Date = Date()) { held = Held(build: build, at: Int(now.timeIntervalSince1970)) }

    func start() { lock.withLock { write() } }

    func record(_ event: DiagEvent) {
        guard event.code == .readFailed, case .reason(let collection)? = event.values["collection"],
            case .int(let code)? = event.values["code"]
        else { return }
        lock.withLock {
            held.faults["\(collection) \(code)", default: 0] += 1
            write()
        }
    }

    private func write() {
        guard let bytes = try? JSONEncoder().encode(held) else { return }
        try? bytes.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
