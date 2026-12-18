import CryptoKit
import Security
import SwiftUI
import UIKit

// Probe 1: can the app read a kSecAttrAccessibleAfterFirstUnlock keychain item
// in the background while the phone is locked? Penchant's journal key item uses
// that class; this stores a random test key the same way, in the probe's own
// keychain group, under a service only the probe uses.
//
// No Lock Screen tap: Start begins a background task, the person locks the
// phone, and the app reads both items once a second until the system suspends
// it. iOS is reported (not documented) to withdraw WhenUnlocked items and protected data about 10 s after a
// lock with a passcode, inside the roughly 30 s a background task gets.
struct KeySample: Codable {
    var at: Date
    var state: String
    var remaining: Double?
    var protectedData: Bool
    var keyStatus: Int32            // OSStatus of the AfterFirstUnlock read
    var keyMatches: Bool
    var controlStatus: Int32        // OSStatus of the WhenUnlocked read

    var locked: Bool { state != "active" && !protectedData }
}

struct KeyResult: Codable {
    var armedAt: Date
    var expected: String            // fingerprint of the stored test key
    var armReadOK: Bool             // read back while unlocked, at Start
    var backgroundAt: Date?
    var willLockAt: Date?           // protectedDataWillBecomeUnavailable
    var expiredAt: Date?            // the background task's expiration handler
    var returnedAt: Date?
    var samples: [KeySample] = []

    var lockedSamples: [KeySample] { samples.filter(\.locked) }
    /// YES: every read while locked returned the key. NO: one failed.
    /// nil: no sample was taken while locked.
    var passed: Bool? {
        let l = lockedSamples
        guard !l.isEmpty else { return nil }
        return l.allSatisfy { $0.keyStatus == errSecSuccess && $0.keyMatches }
    }
    /// The control proves the phone really was locked: a WhenUnlocked item must be refused.
    var controlRefused: Bool { lockedSamples.contains { $0.controlStatus == errSecInteractionNotAllowed } }
    var lastSample: Date? { samples.last?.at }
}

@MainActor
enum KeyProbe {
    static let service = "com.screendead.penchant.probe.m0-key"
    static let keyAccount = "after-first-unlock"
    static let controlAccount = "when-unlocked"
    static let file = "key-result.json"

    static let run = BackgroundRun()
    private static var lockObserver: NSObjectProtocol?

    static func load() -> KeyResult? { ProbeFile.load(KeyResult.self, file) }
    static func save(_ r: KeyResult) { ProbeFile.save(r, file) }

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
        run.stop()
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
        ProbeFile.remove(file)
    }

    static func start() {
        let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        put(keyAccount, key, kSecAttrAccessibleAfterFirstUnlock)
        put(controlAccount, key, kSecAttrAccessibleWhenUnlocked)
        let (s, back) = read(keyAccount)
        save(KeyResult(armedAt: Date(), expected: fingerprint(key), armReadOK: s == errSecSuccess && back == key))

        if lockObserver == nil {
            lockObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    guard run.running, var r = load(), r.willLockAt == nil else { return }
                    r.willLockAt = Date()
                    save(r)
                }
            }
        }
        run.onTick = { t in
            guard var r = load() else { return }
            let (ks, kd) = read(keyAccount)
            r.backgroundAt = run.backgroundAt
            r.samples.append(KeySample(at: t.at, state: t.state, remaining: t.remaining,
                                       protectedData: t.protectedData, keyStatus: ks,
                                       keyMatches: kd.map { fingerprint($0) == r.expected } ?? false,
                                       controlStatus: read(controlAccount).0))
            save(r)
        }
        run.onExpire = { at in
            guard var r = load() else { return }
            r.expiredAt = at
            save(r)
        }
        run.onReturn = { at in
            guard var r = load() else { return }
            r.returnedAt = at
            save(r)
        }
        run.start(name: "probe.key-read")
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
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        List {
            Section {
                Verdict(title: "Key read while locked", value: result?.passed)
                if let r = result {
                    if r.passed == nil, r.backgroundAt != nil, !KeyProbe.run.running {
                        Text("No read happened while the data was locked: the background time ended first, or the phone has no passcode. Run it again and lock the phone at once.")
                            .foregroundStyle(.orange)
                    }
                    if r.passed != nil {
                        Text(r.controlRefused
                             ? "Control refused while locked: the phone really was locked."
                             : "Control never refused: treat this run with suspicion.")
                            .foregroundStyle(r.controlRefused ? Color.secondary : Color.orange)
                    }
                }
            }
            Section("Steps") {
                Text("1. Tap Start. 2. Lock the phone at once with the side button. 3. Leave it locked for 1 minute. 4. Unlock, open Probe › 1, screenshot.")
                Button("Start") {
                    KeyProbe.start()
                    result = KeyProbe.load()
                }
                Button("Remove test keys", role: .destructive) {
                    KeyProbe.removeKeys()
                    result = nil
                }
            }
            if let r = result {
                Section("Record") {
                    row("Started", clock(r.armedAt))
                    row("Read back at Start", r.armReadOK ? "OK" : "FAILED")
                    row("Left the screen", clock(r.backgroundAt))
                    row("Data lock announced", clock(r.willLockAt))
                    row("Background time ended", clock(r.expiredAt))
                    row("Last read", clock(r.lastSample))
                    row("Reads while locked", "\(r.lockedSamples.count) of \(r.samples.count)")
                    if let b = r.backgroundAt, let last = r.lastSample {
                        row("Ran in background", "\(Int(last.timeIntervalSince(b).rounded())) s")
                    }
                    if let s = r.lockedSamples.first {
                        row("First locked read", clock(s.at))
                        row("AfterFirstUnlock key", KeyProbe.describe(s.keyStatus))
                        row("Key matches", s.keyMatches ? "yes" : "no")
                        row("WhenUnlocked control", KeyProbe.describe(s.controlStatus))
                    }
                }
                Section("Every read (newest first)") {
                    ForEach(Array(r.samples.enumerated().reversed()), id: \.offset) { _, s in
                        Text("\(clock(s.at)) \(s.state.prefix(4)) data:\(s.protectedData ? "on " : "OFF") rem:\(s.remaining.map { String(Int($0)) } ?? "-") key:\(s.keyStatus)\(s.keyMatches ? "=" : "≠") ctl:\(s.controlStatus)")
                            .font(.caption2).monospaced()
                    }
                }
            }
        }
        .navigationTitle("Key read")
        .onReceive(tick) { _ in result = KeyProbe.load() }
        .onChange(of: phase) { _, p in if p == .active { result = KeyProbe.load() } }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).monospaced() }
    }
}
