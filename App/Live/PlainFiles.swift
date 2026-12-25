import Foundation

/// What would stay on the phone in plain text once it was done with.
enum PlainFiles {
    /// At launch, before anything asks for a URL: the shared web cache is made on its first use, and sessions keep the
    /// one they got.
    static func clear(home: URL = .homeDirectory, bundle: String? = Bundle.main.bundleIdentifier) {
        let fm = FileManager.default
        // iOS keeps the replies of `URLSession.shared` on the disk, and Firebase Functions streams over it, so its cache
        // held the last message to the coach whole: the words, the photos, the parts of the journal sent with them, the
        // sign-in token and the reply. Nothing the app fetches is worth keeping.
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
        for name in ["Cache.db", "Cache.db-wal", "Cache.db-shm", "fsCachedData"] {
            if let bundle { try? fm.removeItem(at: home.appending(path: "Library/Caches/\(bundle)/\(name)")) }
        }
        func holds(_ folder: String) -> [URL] {
            (try? fm.contentsOfDirectory(at: home.appending(path: folder), includingPropertiesForKeys: nil)) ?? []
        }
        // An export, a report or a debug bundle whose share sheet never answered, as when the app was closed under it.
        for left in holds("tmp") { try? fm.removeItem(at: left) }
        // The Flutter app's share sheet kept a copy of every export here, each in a folder named by a UUID, and never
        // took one away. `health-sync.json` was its list of the days Health had changed.
        for folder in holds("Library/Caches") where UUID(uuidString: folder.lastPathComponent) != nil {
            let files = holds("Library/Caches/\(folder.lastPathComponent)")
            if files.allSatisfy({ $0.lastPathComponent.hasPrefix("penchant-") }) { try? fm.removeItem(at: folder) }
        }
        try? fm.removeItem(at: home.appending(path: "Library/Caches/health-sync.json"))
    }
}
