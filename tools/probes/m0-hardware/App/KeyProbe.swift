import CryptoKit
import Security
import SwiftUI
import UIKit
import UserNotifications

// Probe 1: can a notification action that does not open the app read a keychain
// item while the phone is locked? Penchant's journal key item is
// kSecAttrAccessibleAfterFirstUnlock; this stores a random test key the same way,
// in the probe's own keychain group, under a service only the probe uses.
struct KeyResult: Codable {
    var armedAt: Date
    var expected: String            // fingerprint of the stored test key
    var armReadOK: Bool             // read back while unlocked, at arming
    var handledAt: Date?
    var actionID: String?
    var appState: String?
    var protectedDataAvailable: Bool?
    var keyStatus: Int32?           // OSStatus of the AfterFirstUnlock read
    var keyMatches: Bool?
    var controlStatus: Int32?       // OSStatus of the WhenUnlocked read

    var lockedTest: Bool {
        actionID == KeyProbe.actionID && appState != "active" && protectedDataAvailable == false
    }
    var passed: Bool? {
        guard handledAt != nil, lockedTest else { return nil }
        return keyStatus == errSecSuccess && keyMatches == true
    }
}

enum KeyProbe {
    static let service = "com.screendead.penchant.probe.m0-key"
    static let keyAccount = "after-first-unlock"
    static let controlAccount = "when-unlocked"
    static let actionID = "probe.read-key"
    static let categoryID = "probe.key"

    static let category = UNNotificationCategory(
        identifier: categoryID,
        // Empty options: .foreground would open the app and
        // .authenticationRequired would make the phone unlock first. Either
        // would void the test.
        actions: [UNNotificationAction(identifier: actionID, title: "Read key", options: [])],
        intentIdentifiers: [])

    static var resultURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("key-result.json")
    }

    static func load() -> KeyResult? {
        guard let d = try? Data(contentsOf: resultURL) else { return nil }
        return try? JSONDecoder().decode(KeyResult.self, from: d)
    }

    static func save(_ r: KeyResult) {
        // No file protection, so a failed write can never pass for a failed read.
        if let d = try? JSONEncoder().encode(r) { try? d.write(to: resultURL, options: [.atomic, .noFileProtection]) }
    }

    static func fingerprint(_ d: Data) -> String {
        Data(SHA256.hash(data: d).prefix(6)).base64EncodedString()
    }

    static func put(_ account: String, _ value: Data, _ accessible: CFString) {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                       kSecAttrAccount: account] as CFDictionary)
        SecItemAdd([kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                    kSecAttrAccount: account, kSecAttrAccessible: accessible,
                    kSecAttrSynchronizable: false, kSecValueData: value] as CFDictionary, nil)
    }

    static func read(_ account: String) -> (OSStatus, Data?) {
        var out: CFTypeRef?
        let s = SecItemCopyMatching([kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                     kSecAttrAccount: account, kSecMatchLimit: kSecMatchLimitOne,
                                     kSecReturnData: true] as CFDictionary, &out)
        return (s, out as? Data)
    }

    static func removeKeys() {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
        try? FileManager.default.removeItem(at: resultURL)
    }

    static func arm(delay: TimeInterval) async -> String? {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return "Notifications are off for Probe. Turn them on in Settings." }
        let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        put(keyAccount, key, kSecAttrAccessibleAfterFirstUnlock)
        put(controlAccount, key, kSecAttrAccessibleWhenUnlocked)
        let (s, back) = read(keyAccount)
        save(KeyResult(armedAt: Date(), expected: fingerprint(key),
                       armReadOK: s == errSecSuccess && back == key))
        let content = UNMutableNotificationContent()
        content.title = "Probe"
        content.body = "Long-press, then tap Read key. Keep the phone locked."
        content.categoryIdentifier = categoryID
        content.sound = .default
        let req = UNNotificationRequest(identifier: "probe.key", content: content,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
        center.removeAllPendingNotificationRequests()
        do { try await center.add(req) } catch { return "Could not schedule: \(error.localizedDescription)" }
        return nil
    }

    static func handle(actionID: String) {
        var r = load() ?? KeyResult(armedAt: .distantPast, expected: "", armReadOK: false)
        let app = UIApplication.shared
        r.handledAt = Date()
        r.actionID = actionID
        switch app.applicationState {
        case .active: r.appState = "active"
        case .inactive: r.appState = "inactive"
        case .background: r.appState = "background"
        @unknown default: r.appState = "unknown"
        }
        r.protectedDataAvailable = app.isProtectedDataAvailable
        let (ks, kd) = read(keyAccount)
        r.keyStatus = ks
        r.keyMatches = kd.map { fingerprint($0) == r.expected } ?? false
        r.controlStatus = read(controlAccount).0
        save(r)
    }

    static func describe(_ s: Int32?) -> String {
        guard let s else { return "—" }
        if s == errSecSuccess { return "read OK" }
        if s == errSecInteractionNotAllowed { return "refused, locked (\(s))" }
        if s == errSecItemNotFound { return "not found (\(s))" }
        return "error \(s)"
    }
}

struct KeyProbeView: View {
    @Environment(\.scenePhase) private var phase
    @State private var result = KeyProbe.load()
    @State private var message: String?
    private let delay = Args.double("notifyDelay") ?? 60

    var body: some View {
        List {
            Section {
                Verdict(title: "Key read while locked", value: result?.passed)
                if let r = result, r.handledAt != nil, !r.lockedTest {
                    Text("Not a locked test. Run it again with the phone locked.").foregroundStyle(.orange)
                }
            }
            Section("Steps") {
                Text("1. Tap Start. 2. Lock the phone at once. 3. Wait for the notification (\(Int(delay)) s). 4. Long-press it and tap Read key, without unlocking. 5. Unlock and open Probe.")
                Button("Start") {
                    Task {
                        message = await KeyProbe.arm(delay: delay)
                        result = KeyProbe.load()
                    }
                }
                Button("Remove test keys", role: .destructive) {
                    KeyProbe.removeKeys()
                    result = nil
                }
                if let message { Text(message).foregroundStyle(.red) }
            }
            if let r = result {
                Section("Record") {
                    row("Armed", r.armedAt.formatted(date: .omitted, time: .standard))
                    row("Read back when armed", r.armReadOK ? "OK" : "FAILED")
                    row("Action ran", r.handledAt?.formatted(date: .omitted, time: .standard) ?? "not yet")
                    row("Action", r.actionID ?? "—")
                    row("App state", r.appState ?? "—")
                    row("Protected data available", r.protectedDataAvailable.map { $0 ? "yes (unlocked)" : "no (locked)" } ?? "—")
                    row("AfterFirstUnlock key", KeyProbe.describe(r.keyStatus))
                    row("Key matches", r.keyMatches.map { $0 ? "yes" : "no" } ?? "—")
                    row("WhenUnlocked control", KeyProbe.describe(r.controlStatus))
                }
            }
        }
        .navigationTitle("Key read")
        .onChange(of: phase) { _, p in if p == .active { result = KeyProbe.load() } }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).monospaced() }
    }
}
