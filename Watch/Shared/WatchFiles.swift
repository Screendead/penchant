import Foundation
import Wire

/// The phone's last context as the Watch app saved it, for the next launch and for complications, the control and
/// the relevant widget. Names, units, totals and ids only.
enum WatchFiles {
    private static let contextKey = "watch.context"
    private static let extrasKey = "watch.extras"
    private static let uncountedKey = "watch.uncounted"
    private static let unsentKey = "watch.unsent"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: AppGroup.id) }

    static func save(context: WatchContext?, extras: WatchExtras) {
        defaults?.set(context.flatMap { try? JSONEncoder().encode($0) }, forKey: contextKey)
        defaults?.set(try? JSONEncoder().encode(Saved(caps: extras.caps, checkIn: extras.checkIn, theme: extras.theme)), forKey: extrasKey)
    }

    static func load() -> (context: WatchContext?, extras: WatchExtras) {
        let context = defaults?.data(forKey: contextKey).flatMap { try? JSONDecoder().decode(WatchContext.self, from: $0) }
        let saved = defaults?.data(forKey: extrasKey).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        return (
            context?.version == WatchContext.supportedVersion ? context : nil,
            saved.map { WatchExtras(caps: $0.caps, checkIn: $0.checkIn, theme: $0.theme) } ?? WatchExtras()
        )
    }

    /// This watch's logs that the saved context does not count.
    static var uncounted: [WatchMessage] {
        get { messages(uncountedKey) }
        set { defaults?.set(newValue.map(\.dictionary), forKey: uncountedKey) }
    }

    /// Logs and undos not yet given to WatchConnectivity.
    static var unsent: [WatchMessage] {
        get { messages(unsentKey) }
        set { defaults?.set(newValue.map(\.dictionary), forKey: unsentKey) }
    }

    private static func messages(_ key: String) -> [WatchMessage] {
        (defaults?.array(forKey: key) as? [[String: Any]] ?? []).compactMap(WatchMessage.init(dictionary:))
    }

    private struct Saved: Codable {
        var caps: [String]
        var checkIn: DueCheckIn?
        var theme: String
    }
}
