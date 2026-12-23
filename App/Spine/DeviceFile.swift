import Foundation
import Store
import Synchronization

/// One sealed file on this phone for the signed-in journal, under the directory sign-out deletes. Sealed with the
/// journal key and bound to `device-file/v1/{uid}/{name}`, so a file copied to another name or account never opens.
struct SealedDeviceFile: Sendable {
    let url: URL
    let context: String
    let sealer: Sealer
    let gate: DeviceFileGate
    let protection: Data.WritingOptions
    /// Called with the bytes after each write that landed.
    var wrote: (@Sendable (Data) -> Void)?

    init(directory: URL, uid: String, name: DeviceFileName, sealer: Sealer, gate: DeviceFileGate = DeviceFileGate()) {
        url = directory.appending(path: name.rawValue)
        context = SealContext.deviceFile(uid: uid, name: name.rawValue)
        self.sealer = sealer
        self.gate = gate
        protection = name.opensWhileLocked ? .completeFileProtectionUntilFirstUserAuthentication : .completeFileProtection
    }

    /// Nil when the file is absent or will not open.
    func read() -> Data? {
        guard let envelope = try? Data(contentsOf: url) else {
            if heldByLock { gate.miss(url) }
            return nil
        }
        gate.found(url)
        return try? sealer.openFile(envelope, context: context)
    }

    /// The file is there and the phone, still locked, will not give it: not the same as absent.
    var heldByLock: Bool {
        FileManager.default.fileExists(atPath: url.path) && (try? Data(contentsOf: url)) == nil
    }

    /// Asked for while the phone was locked and not read since.
    var missed: Bool { gate.missed(url) }

    /// Does nothing once the gate is shut: a write landing after sign-out or erase removed the folder would make it
    /// again. Nor over a file the lock kept from being read: what is written then knows nothing of what the file holds.
    func write(_ bytes: Data) {
        guard gate.isOpen, !missed else { return }
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do { try sealer.sealFile(bytes, context: context).write(to: url, options: [.atomic, protection]) } catch { return }
        wrote?(bytes)
    }

    func delete() { try? FileManager.default.removeItem(at: url) }

    func read<T: Decodable>(_ type: T.Type) -> T? { read().flatMap { try? JSONDecoder().decode(type, from: $0) } }

    func write<T: Encodable>(_ value: T) { if let data = try? JSONEncoder().encode(value) { write(data) } }
}

/// Shut when the journal closes or an erase begins; every file the journal handed out stops writing at once, even
/// one a task took before.
final class DeviceFileGate: Sendable {
    private let open = Mutex(true)
    private let behindTheLock = Mutex<Set<URL>>([])

    func miss(_ url: URL) { behindTheLock.withLock { _ = $0.insert(url) } }
    func found(_ url: URL) { behindTheLock.withLock { _ = $0.remove(url) } }
    func missed(_ url: URL) -> Bool { behindTheLock.withLock { $0.contains(url) } }

    var isOpen: Bool { open.withLock { $0 } }

    func shut() { open.withLock { $0 = false } }

    func reopen() { open.withLock { $0 = true } }
}
