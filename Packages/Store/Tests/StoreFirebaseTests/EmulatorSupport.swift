@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import Foundation
import Testing
@testable import StoreFirebase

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

    /// A new email account on the Auth emulator, signed in.
    static func signUp(_ h: FirebaseHandles) async throws -> String {
        let email = "u\(UUID().uuidString.prefix(12).lowercased())@example.test"
        let result = try await h.auth.createUser(withEmail: email, password: "emulator-only-password")
        return result.user.uid
    }
}
