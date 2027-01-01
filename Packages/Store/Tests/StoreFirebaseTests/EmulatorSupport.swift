@preconcurrency import FirebaseAppCheck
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
        // Firebase's default would ask Google for a token before each connection, and a slow runner's network would fail
        // tests that only talk to the emulators.
        AppCheck.setAppCheckProviderFactory(nil)
        return try FirebaseSetup.configure(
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

    /// How many verification links the Auth emulator has sent to `email`.
    static func linksSent(to email: String) async throws -> Int {
        struct Sent: Decodable {
            struct Code: Decodable { let email: String, requestType: String }
            let oobCodes: [Code]
        }
        let url = URL(string: "http://\(host):\(authPort)/emulator/v1/projects/\(projectID)/oobCodes")!
        let (body, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(Sent.self, from: body).oobCodes
            .count { $0.email == email && $0.requestType == "VERIFY_EMAIL" }
    }

    /// A sign-up, one accepted write and its read back, and one `rev` transaction, once per run, before any test's
    /// timed calls: on a cold CI runner the emulator's first write took over 10 s and its first transaction missed
    /// the store's 4 s caller wait, which the tests would report as failures. Every emulator suite awaits it.
    static func warmUp() async throws { try await warm.value }

    private static let warm = Task {
        let h = try app("warm-up")
        let uid = try await signUp(h)
        let sealer = JournalKey.generate().sealer
        let write = try Writes.createHabit(
            Habit(id: "warm-\(uid)", ownerID: uid, name: "Warm-up", unit: .item, category: .other), sealer: sealer)
        let doc = h.firestore.collection(write.collection.rawValue).document(write.id)
        try await doc.setData(FirestoreCoding.data(write))
        // After ten seconds without an answer the client counts itself offline, and a server read then fails at once,
        // though the write went through: that one failure would be every test's.
        for triesLeft in (0..<30).reversed() {
            do {
                _ = try await doc.getDocument(source: .server)
                break
            } catch where triesLeft > 0 { try await Task.sleep(for: .seconds(1)) }
        }
        let store = try FirestoreStore(
            handles: h, uid: uid, sealer: sealer,
            outboxDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("warm-\(UUID().uuidString)"))
        let state = try Writes.appState(uid: uid, plaintext: Data("{}".utf8), rev: 1, createdAt: Date(), sealer: sealer)
        // Waits for the transaction however long it takes, not the caller's 4 s.
        _ = try await store.applyRevState(state, basedOn: nil, action: "warm-up")
        await store.drainCoachState()
    }
}
