import UIKit

/// Keeps the app running after it leaves the screen with
/// `beginBackgroundTask(withName:expirationHandler:)` and calls `tick` once a
/// second until the system's time runs out, the app is opened again, or
/// `stop()`. Probes 1 and 5 both measure what this buys on a phone.
///
/// The task is begun at the tap, while the app is in the foreground: Apple says
/// to begin it before backgrounding, and `backgroundTimeRemaining` is valid only
/// for a task begun in the foreground.
@MainActor
final class BackgroundRun {
    struct Tick {
        let at: Date
        let state: String
        let remaining: Double?      // nil while in the foreground (the value is effectively infinite)
        let protectedData: Bool
    }

    private var task: UIBackgroundTaskIdentifier = .invalid
    private var loop: Task<Void, Never>?
    private var activeObserver: NSObjectProtocol?
    private(set) var backgroundAt: Date?
    private(set) var running = false

    var onTick: (Tick) -> Void = { _ in }
    var onExpire: (Date) -> Void = { _ in }
    var onReturn: (Date) -> Void = { _ in }

    static func stateName(_ s: UIApplication.State) -> String {
        switch s {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }

    func start(name: String, limit: TimeInterval = 600) {
        stop()
        running = true
        backgroundAt = nil
        let app = UIApplication.shared
        task = app.beginBackgroundTask(withName: name) { [weak self] in
            // Called on the main thread shortly before the time reaches 0.
            MainActor.assumeIsolated {
                guard let self else { return }
                self.onExpire(Date())
                self.stop()
            }
        }
        activeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.backgroundAt != nil else { return }
                self.onReturn(Date())
                self.stop()
            }
        }
        let started = Date()
        loop = Task { @MainActor [weak self] in
            while let self, self.running, Date().timeIntervalSince(started) < limit {
                let app = UIApplication.shared
                let state = app.applicationState
                if state == .background, self.backgroundAt == nil { self.backgroundAt = Date() }
                let r = app.backgroundTimeRemaining
                self.onTick(Tick(at: Date(), state: Self.stateName(state),
                                 remaining: state == .active || r > 1e6 ? nil : r,
                                 protectedData: app.isProtectedDataAvailable))
                try? await Task.sleep(for: .seconds(1))
            }
            self?.stop()
        }
    }

    func stop() {
        running = false
        loop?.cancel()
        loop = nil
        if let o = activeObserver { NotificationCenter.default.removeObserver(o) }
        activeObserver = nil
        if task != .invalid {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
    }
}

/// Writes a probe's record with no file protection, so a locked phone can never
/// make a failed write look like a failed read.
enum ProbeFile {
    static func url(_ name: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    }

    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let d = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    static func save<T: Encodable>(_ value: T, _ name: String) {
        if let d = try? JSONEncoder().encode(value) { try? d.write(to: url(name), options: [.atomic, .noFileProtection]) }
    }

    static func remove(_ name: String) { try? FileManager.default.removeItem(at: url(name)) }
}

func clock(_ d: Date?) -> String { d?.formatted(date: .omitted, time: .standard) ?? "—" }
