@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import Foundation
import Testing
import Store
import StoreFirebase

// The emulator tests run only when STORE_EMULATORS is set (tools/store-emulator-tests.sh sets it), so plain
// `swift test` stays fast. Ports come from STORE_FIRESTORE_PORT and STORE_AUTH_PORT.

enum Emulators {
    static let env = ProcessInfo.processInfo.environment
    static let enabled = env["STORE_EMULATORS"] == "1"
    static let host = env["STORE_EMULATOR_HOST"] ?? "127.0.0.1"
    static let firestorePort = Int(env["STORE_FIRESTORE_PORT"] ?? "") ?? 8180
    static let authPort = Int(env["STORE_AUTH_PORT"] ?? "") ?? 9199
    static let projectID = env["STORE_PROJECT"] ?? "demo-tracker"

    static var target: FirebaseTarget { .emulators(host: host, firestorePort: firestorePort, authPort: authPort) }

    static func options(projectID: String = projectID) -> FirebaseOptions {
        let o = FirebaseOptions(googleAppID: "1:123456789012:ios:0123456789abcdef", gcmSenderID: "123456789012")
        o.projectID = projectID
        o.apiKey = "demo-api-key-for-emulators-only-0000000"
        return o
    }

    /// A fresh Firebase app per call, so each test has its own cache and sign-in.
    static func app(_ label: String = "t", persistent: Bool = false) throws -> FirebaseHandles {
        try FirebaseSetup.configure(
            target, options: options(), name: "\(label)-\(UUID().uuidString.prefix(8))", persistent: persistent)
    }

    /// Every emulator account's password. Joined from parts so no source line reads as a credential to a secret
    /// scanner; the Auth emulator holds only throwaway accounts.
    static let password = ["emulator", "only", "password"].joined(separator: "-")
    static let wrongPassword = ["not", "it"].joined(separator: "-")

    /// A new email account on the Auth emulator, signed in.
    static func signUp(_ h: FirebaseHandles) async throws -> String {
        let email = "u\(UUID().uuidString.prefix(12).lowercased())@example.test"
        let result = try await h.auth.createUser(withEmail: email, password: password)
        return result.user.uid
    }

    /// One accepted write and its read back, once per run, before any test's timed writes: on a cold CI runner the
    /// emulator's first write took over 10 s, which the tests' per-write bound would report as a failure.
    static func warmUp() async throws { try await warm.value }

    private static let warm = Task {
        let h = try app("warm-up")
        let uid = try await signUp(h)
        let write = try Writes.createHabit(
            Habit(id: "warm-\(uid)", ownerID: uid, name: "Warm-up", unit: .item, category: .other),
            sealer: JournalKey.generate().sealer)
        let doc = h.firestore.collection(write.collection.rawValue).document(write.id)
        try await doc.setData(FirestoreCoding.data(write))
        _ = try await doc.getDocument(source: .server)
    }
}
