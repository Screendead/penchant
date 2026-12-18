import CryptoKit
import FirebaseCore
import FirebaseFirestore
import Security
import SwiftUI

// Probe 1: the frozen Flutter app's journal key, as flutter_secure_storage_darwin
// 0.3.2 wrote it (lib/crypto/key_store.dart on master): generic password,
// service "flutter_secure_storage_service", account "penchant.journal-key.<uid>",
// no access group in the query, value JSON {"v":1,"key":<base64>,"recovery":...}.
struct OldKey {
    let keyID: String
    let accessible: String
    let synchronizable: Bool
    let accessGroup: String
}

enum OldKeychain {
    static func read() -> (status: OSStatus, keys: [OldKey]) {
        let list: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "flutter_secure_storage_service",
            kSecAttrSynchronizable: kSecAttrSynchronizableAny,
            kSecMatchLimit: kSecMatchLimitAll,
            kSecReturnAttributes: true,
        ]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(list as CFDictionary, &out)
        guard status == errSecSuccess, let items = out as? [[CFString: Any]] else { return (status, []) }
        var keys: [OldKey] = []
        for attrs in items {
            guard let account = attrs[kSecAttrAccount] as? String,
                  account.hasPrefix("penchant.journal-key.") else { continue }
            let sync = (attrs[kSecAttrSynchronizable] as? Bool) ?? ((attrs[kSecAttrSynchronizable] as? NSNumber)?.boolValue ?? false)
            let one: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: "flutter_secure_storage_service",
                kSecAttrAccount: account,
                kSecAttrSynchronizable: sync,
                kSecMatchLimit: kSecMatchLimitOne,
                kSecReturnData: true,
            ]
            var data: CFTypeRef?
            guard SecItemCopyMatching(one as CFDictionary, &data) == errSecSuccess,
                  let bytes = data as? Data,
                  let json = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                  let b64 = json["key"] as? String,
                  let key = Data(base64Encoded: b64) else { continue }
            keys.append(OldKey(
                keyID: keyIDOf(key),
                accessible: (attrs[kSecAttrAccessible] as? String) ?? "?",
                synchronizable: sync,
                accessGroup: (attrs[kSecAttrAccessGroup] as? String) ?? "?"))
        }
        return (status, keys)
    }

    // keyIDOf in lib/crypto/key_service.dart: base64Url of the first 16 bytes of
    // SHA-256("penchant:v1:journal-key-id:" + key), with padding as Dart writes it.
    static func keyIDOf(_ key: Data) -> String {
        var input = Data("penchant:v1:journal-key-id:".utf8)
        input.append(key)
        let digest = Data(SHA256.hash(data: input).prefix(16))
        return digest.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
    }
}

// Probe 2: a write queued offline survives the process being killed.
@MainActor
final class QueueProbe: ObservableObject {
    @Published var lines: [String] = []
    private var listener: ListenerRegistration?

    func start(mode: String) {
        let options = FirebaseOptions(googleAppID: "1:000000000000:ios:0000000000000000", gcmSenderID: "000000000000")
        options.projectID = "demo-m0probe"
        options.apiKey = "demo-key"
        FirebaseApp.configure(options: options)
        let db = Firestore.firestore()
        // Assigning settings after useEmulator drops its plaintext flag (TLS
        // handshake errors against the emulator), so set everything in one go.
        let settings = FirestoreSettings()
        settings.host = "127.0.0.1:8080"
        settings.isSSLEnabled = false
        settings.cacheSettings = PersistentCacheSettings()
        db.settings = settings

        switch mode {
        case "offlineWrite":
            db.disableNetwork { _ in
                let id = UUID().uuidString
                UserDefaults.standard.set(id, forKey: "queuedDocID")
                db.collection("probes").document(id).setData(["queuedAt": Date().timeIntervalSince1970])
                self.lines.append("network off; queued probes/\(id.prefix(8))")
                self.watch(db, id: id)
            }
        case "online":
            guard let id = UserDefaults.standard.string(forKey: "queuedDocID") else {
                lines.append("no queued doc id"); return
            }
            lines.append("relaunched online; watching probes/\(id.prefix(8)), writing nothing")
            watch(db, id: id)
        default:
            lines.append("queue probe idle (launch with -probeMode offlineWrite|online)")
        }
    }

    private func watch(_ db: Firestore, id: String) {
        listener = db.collection("probes").document(id).addSnapshotListener(includeMetadataChanges: true) { snap, _ in
            guard let snap else { return }
            let state = !snap.exists ? "absent" : (snap.metadata.hasPendingWrites ? "pending (local only)" : "acknowledged by emulator")
            self.lines.append("\(Date().formatted(date: .omitted, time: .standard)) doc \(state), fromCache=\(snap.metadata.isFromCache)")
        }
    }
}

@main
struct ProbeApp: App {
    @StateObject private var queue = QueueProbe()
    private let mode = UserDefaults.standard.string(forKey: "probeMode") ?? ""
    private let keychain = OldKeychain.read()

    var body: some Scene {
        WindowGroup {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("M0 probe (Swift)").font(.title2.bold())
                        Text("1 · Old Flutter keychain item").font(.headline)
                        if keychain.keys.isEmpty {
                            Text("NOT FOUND (OSStatus \(keychain.status))").foregroundStyle(.red)
                        }
                        ForEach(keychain.keys, id: \.keyID) { k in
                            Text("FOUND, nothing typed").foregroundStyle(.green).bold()
                            Text("keyID \(k.keyID)").font(.body.monospaced())
                            Text("accessible \(k.accessible) · synced \(k.synchronizable ? "yes" : "no")")
                            Text("group \(k.accessGroup)").font(.caption.monospaced())
                        }
                        Text("2 · Offline write across a kill").font(.headline)
                        ForEach(Array(queue.lines.enumerated()), id: \.offset) { Text($0.element).font(.caption) }
                        Text("3 · Widget intent markers").font(.headline)
                        Text("LiveActivityIntent: \(Marker.group.string(forKey: "mark.liveActivityIntent") ?? "none")").font(.caption)
                        Text("AppIntent: \(Marker.group.string(forKey: "mark.plainAppIntent") ?? "none")").font(.caption)
                        Text("this app: \(Bundle.main.bundleIdentifier ?? "?") pid \(getpid())").font(.caption)
                    }
                    .padding()
                }
            }
            .task { queue.start(mode: mode) }
        }
    }
}
