import Foundation

/// The system's own cache of web replies, on the disk in plain text. Firebase Functions streams over `URLSession.shared`,
/// so it held the last message to the coach whole: the words, the photos, the parts of the journal sent with them, the
/// sign-in token and the reply. Nothing the app fetches is worth keeping.
enum WebCache {
    /// Before anything asks for a URL: the shared cache is made on its first use, and sessions keep the one they got.
    static func off(in caches: URL = .cachesDirectory, bundle: String? = Bundle.main.bundleIdentifier) {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
        guard let bundle else { return }
        // What the builds before this one left.
        for name in ["Cache.db", "Cache.db-wal", "Cache.db-shm", "fsCachedData"] {
            try? FileManager.default.removeItem(at: caches.appending(path: bundle).appending(path: name))
        }
    }
}
