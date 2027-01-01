@preconcurrency import FirebaseAppCheck
@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import DeviceCheck
import Foundation

/// Where the app's Firebase talks to.
public enum FirebaseTarget: Sendable, Equatable {
    /// The options in the bundle's `GoogleService-Info.plist`.
    case production
    /// The local emulators. Only a `demo-` project is accepted: a `demo-` project has no cloud counterpart, so
    /// nothing run under it can reach the live database.
    case emulators(host: String, firestorePort: Int, authPort: Int)
}

public enum FirebaseSetupError: Error, Equatable {
    /// The emulator flag is set but the project is not a `demo-` project.
    case notDemoProject(String)
    case missingOptions
}

/// The one Firebase setup. Everything Firestore and Auth needs is configured here, and nowhere else.
public struct FirebaseHandles: @unchecked Sendable {
    public let app: FirebaseApp
    public let auth: Auth
    public let firestore: Firestore
    let target: FirebaseTarget
    let persistent: Bool

    /// After `terminate` only `clearPersistence` may be called on `firestore`; this is the app's next instance with
    /// the same settings. Unchanged when `firestore` was never terminated, since the app still returns it and its
    /// settings can no longer be set.
    public func reopened() -> FirebaseHandles {
        let next = Firestore.firestore(app: app)
        guard next !== firestore else { return self }
        EndedFirestores.began(next)
        next.settings = FirebaseSetup.settings(target, persistent: persistent)
        return FirebaseHandles(app: app, auth: auth, firestore: next, target: target, persistent: persistent)
    }
}

public enum FirebaseSetup {
    /// Today's cache size, in bytes.
    public static let cacheBytes: Int64 = 100 * 1024 * 1024

    /// Refuses before anything is configured when the emulator flag meets a project that is not `demo-`.
    public static func check(_ target: FirebaseTarget, projectID: String?) throws(FirebaseSetupError) {
        guard case .emulators = target else { return }
        guard let projectID, projectID.hasPrefix("demo-") else { throw .notDemoProject(projectID ?? "") }
    }

    /// Configures a Firebase app (the default one when `name` is nil) and returns its Auth and Firestore.
    /// `persistent` keeps Firestore's disk cache, which holds queued writes across a quit; the host, the plaintext
    /// flag and the cache go in one `FirestoreSettings`, since settings assigned after `useEmulator` dropped the
    /// plaintext flag (M0 probe).
    public static func configure(
        _ target: FirebaseTarget, options: FirebaseOptions? = nil, name: String? = nil, persistent: Bool = true
    ) throws(FirebaseSetupError) -> FirebaseHandles {
        guard let options = options ?? FirebaseOptions.defaultOptions() else { throw .missingOptions }
        try check(target, projectID: options.projectID)
        // Production enforces App Check on Firestore, Auth and every callable, and the factory is read only when an
        // app is configured. The emulators check no token.
        if target == .production { AppCheck.setAppCheckProviderFactory(AttestOrDeviceCheck()) }
        let isNew = (name.map { FirebaseApp.app(name: $0) } ?? FirebaseApp.app()) == nil
        if let name {
            if FirebaseApp.app(name: name) == nil { FirebaseApp.configure(name: name, options: options) }
        } else if FirebaseApp.app() == nil {
            FirebaseApp.configure(options: options)
        }
        let app = name.flatMap { FirebaseApp.app(name: $0) } ?? FirebaseApp.app()!
        let auth = Auth.auth(app: app)
        let firestore = Firestore.firestore(app: app)
        if isNew { EndedFirestores.began(firestore) }
        if case .emulators(let host, _, let authPort) = target { auth.useEmulator(withHost: host, port: authPort) }
        firestore.settings = settings(target, persistent: persistent)
        return FirebaseHandles(app: app, auth: auth, firestore: firestore, target: target, persistent: persistent)
    }

    static func settings(_ target: FirebaseTarget, persistent: Bool) -> FirestoreSettings {
        let settings = FirestoreSettings()
        if case .emulators(let host, let firestorePort, _) = target {
            settings.host = "\(host):\(firestorePort)"
            settings.isSSLEnabled = false
        }
        settings.cacheSettings = persistent
            ? PersistentCacheSettings(sizeBytes: NSNumber(value: cacheBytes))
            : MemoryCacheSettings()
        return settings
    }
}

/// App Attest where the device offers it, else DeviceCheck: the Flutter app's provider
/// (`appleAppAttestWithDeviceCheckFallback`), checked the same way, since the SDK only finds App Attest missing when
/// a token is first asked for and would never fall back.
final class AttestOrDeviceCheck: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
        if DCAppAttestService.shared.isSupported, let attest = AppAttestProvider(app: app) { return attest }
        return DeviceCheckProvider(app: app)
    }
}
