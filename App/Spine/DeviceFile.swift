import Foundation
import Store

/// One sealed file on this phone for the signed-in journal, under the directory sign-out deletes. Sealed with the
/// journal key and bound to `device-file/v1/{uid}/{name}`, so a file copied to another name or account never opens.
struct SealedDeviceFile: Sendable {
    let url: URL
    let context: String
    let sealer: Sealer

    init(directory: URL, uid: String, name: String, sealer: Sealer) {
        url = directory.appending(path: name)
        context = SealContext.deviceFile(uid: uid, name: name)
        self.sealer = sealer
    }

    /// Nil when the file is absent or will not open.
    func read() -> Data? {
        guard let envelope = try? Data(contentsOf: url) else { return nil }
        return try? sealer.openFile(envelope, context: context)
    }

    func write(_ bytes: Data) {
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? sealer.sealFile(bytes, context: context).write(to: url, options: [.atomic, .completeFileProtection])
    }

    func delete() { try? FileManager.default.removeItem(at: url) }

    func read<T: Decodable>(_ type: T.Type) -> T? { read().flatMap { try? JSONDecoder().decode(type, from: $0) } }

    func write<T: Encodable>(_ value: T) { if let data = try? JSONEncoder().encode(value) { write(data) } }
}
